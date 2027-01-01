import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/busy_button.dart';
import '../common/labeled.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'route_people.dart';
import 'route_strings.dart';

/// More than anybody looks through on a lift.
const _maxSaved = 30;

/// Gives the route a name and a time, keeps it on the phone and shares it.
/// Closes with true when that is done.
class SaveRouteSheet extends StatefulWidget {
  const SaveRouteSheet({
    super.key,
    required this.plan,
    required this.name,
    this.startedAt,
    this.people,
  });

  final RoutePlan plan;

  /// Until another one is typed.
  final String name;

  /// When the route is changed on the way: that is no new start.
  final DateTime? startedAt;

  /// Who has the route that this one replaces, null for everybody.
  final Set<String>? people;

  @override
  State<SaveRouteSheet> createState() => _SaveRouteSheetState();
}

enum _Start { now, morning, other }

class _SaveRouteSheetState extends State<SaveRouteSheet> {
  late final _name = TextEditingController(text: widget.name);
  late _Start _start;
  late DateTime _other;
  String? _error;

  /// Who gets it, null for everybody.
  late Set<String>? _people = widget.people;

  /// Nine o'clock today, or tomorrow once that has passed.
  late final DateTime _morning = _next(const TimeOfDay(hour: 9, minute: 0));

  @override
  void initState() {
    super.initState();
    final hour = uiNow().toLocal().hour;
    _start = hour >= 8 && hour < 16 ? _Start.now : _Start.morning;
    _other = _morning;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  static DateTime _next(TimeOfDay time) {
    final now = uiNow().toLocal();
    DateTime on(int day) => DateTime(now.year, now.month, day, time.hour, time.minute);
    // Somebody may well enter a time that has only just passed.
    return on(now.day).isBefore(now.subtract(const Duration(minutes: 30)))
        ? on(now.day + 1)
        : on(now.day);
  }

  DateTime? get _startAt =>
      widget.startedAt ??
      switch (_start) {
        _Start.now => null,
        _Start.morning => _morning,
        _Start.other => _other,
      };

  String _label(DateTime at) {
    final time = context.fmt.time(at);
    return at.day == uiNow().toLocal().day ? time : RouteS.tomorrow(time);
  }

  Future<void> _pick(_Start start) async {
    if (start == _Start.other) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(
          _start == _Start.now ? uiNow().toLocal() : (_startAt ?? _morning).toLocal(),
        ),
      );
      if (time == null || !mounted) return;
      _other = _next(time);
    }
    setState(() {
      _start = start;
      _error = null;
    });
  }

  Future<void> _save({required bool share}) async {
    final services = context.services;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final group = services.group.view.value;
    final typed = _name.text.trim();
    final route = SharedRoute(
      name: typed.isEmpty ? RouteS.nameDefault : typed,
      stops: widget.plan.toStops(startLabel: RouteS.start),
      byMemberId: group.myId ?? '',
      setAt: uiNow(),
      startAt: _startAt,
    );
    if (share) {
      final end = group.group?.expiresAt;
      if (end != null && (route.startAt?.isAfter(end) ?? false)) {
        return setState(() => _error = RouteS.groupEndsBefore);
      }
      try {
        await services.group.setRoute(
          route.name,
          route.stops,
          startAt: route.startAt,
          people: canChoosePeople(group) ? _people : null,
        );
      } on GroupException catch (e) {
        if (mounted) setState(() => _error = S.groupError(e.code));
        return;
      }
    }
    final others = services.routes.book.value.saved.where((r) => r.name != route.name);
    await services.routes.update(
      services.routes.book.value
          .keep([route, ...others.take(_maxSaved - 1)])
          .follow(share ? null : route),
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            share ? sharedText(group, canChoosePeople(group) ? _people : null) : RouteS.saved,
          ),
        ),
      );
    if (mounted) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final group = context.services.group.view.value;
    final admin = group.inGroup && (group.me?.admin ?? false);
    // Whoever had a choice may no longer have it: the others have left.
    final canChoose = canChoosePeople(group);
    final people = canChoose ? _people : null;
    final others = othersIn(group, people ?? const {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(admin ? RouteS.shareTitle : RouteS.saveTitle),
        Labeled(
          RouteS.name,
          child: TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 40,
            decoration: const InputDecoration(counterText: ''),
          ),
        ),
        if (widget.startedAt == null) ...[
          const SizedBox(height: 18),
          Labeled(
            RouteS.setOff,
            child: SegmentedButton<_Start>(
              showSelectedIcon: false,
              emptySelectionAllowed: true,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6, vertical: 10)),
              ),
              segments: [
                for (final start in _Start.values)
                  ButtonSegment(
                    value: start,
                    label: Text(
                      switch (start) {
                        _Start.now => RouteS.now,
                        _Start.morning => _label(_morning),
                        _Start.other when _start == start => _label(_other),
                        _Start.other => RouteS.otherTime,
                      },
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                  ),
              ],
              selected: {_start},
              // Empty when the time already chosen is tapped again, to change it.
              onSelectionChanged: (s) => _pick(s.firstOrNull ?? _start),
            ),
          ),
        ],
        if (canChoose) ...[
          const SizedBox(height: 18),
          RoutePeople(people: people, onChanged: (people) => setState(() => _people = people)),
        ],
        const SizedBox(height: 22),
        ErrorNote(_error),
        if (admin) ...[
          BusyButton(
            label: people == null || others.isEmpty
                ? RouteS.share
                : RouteS.shareWith(RouteS.who(others)),
            onPressed: people != null && others.isEmpty ? null : () => _save(share: true),
          ),
          const SizedBox(height: 10),
          BusyButton(label: RouteS.onlyMe, quiet: true, onPressed: () => _save(share: false)),
        ] else
          BusyButton(label: RouteS.save, onPressed: () => _save(share: false)),
      ],
    );
  }
}
