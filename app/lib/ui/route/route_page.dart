import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/avatar.dart';
import '../common/sheets.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/tell_errors.dart';
import 'back_page.dart';
import 'plan_page.dart';
import 'route_map.dart';
import 'route_mark.dart';
import 'route_strings.dart';
import 'route_watch.dart';

/// The route of the day: on the map, and as a list with times.
class RoutePage extends StatefulWidget {
  const RoutePage({super.key, required this.watch});

  final RouteWatch watch;

  static Future<void> open(BuildContext context, RouteWatch watch) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => RoutePage(watch: watch)));

  @override
  State<RoutePage> createState() => _RoutePageState();
}

class _RoutePageState extends State<RoutePage> {
  final _map = SkiMapController();
  final _current = GlobalKey();
  RouteTrack? _shown;
  StepGroup? _picked;

  RouteWatch get _watch => widget.watch;

  @override
  void initState() {
    super.initState();
    _watch.addListener(_onChange);
    _show();
  }

  @override
  void dispose() {
    _watch.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    // Somebody has taken the route away while it was open.
    if (_watch.route == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.popUntil(context, (route) => route.isFirst);
      });
      return;
    }
    setState(_show);
  }

  /// Once the way is known: all of it on the map, the current stop in the list.
  void _show() {
    final track = _watch.track;
    if (track == null || identical(track, _shown)) return;
    _shown = track;
    _picked = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fit(track.lineFrom(0));
      final row = _current.currentContext;
      if (row != null) unawaited(Scrollable.ensureVisible(row, alignment: 0.2));
    });
  }

  static const _padding = EdgeInsets.fromLTRB(40, 48, 40, 48);

  void _fit(List<GeoPoint> points) => _map.fit(points, padding: _padding);

  void _pick(StepGroup group) {
    final again = _picked == group;
    setState(() => _picked = again ? null : group);
    _fit(again ? _shown!.lineFrom(0) : _lineOf(group));
  }

  List<GeoPoint> _lineOf(StepGroup group) => [
    for (final step in _shown!.plan.steps.getRange(group.first, group.last + 1))
      for (final part in step.parts) ...part.line,
  ];

  @override
  Widget build(BuildContext context) {
    final route = _watch.route;
    if (route == null) return const Scaffold();
    final track = _watch.track;
    return Scaffold(
      appBar: AppBar(
        title: Text(route.name),
        actions: [_Menu(watch: _watch, route: route)],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 4,
            child: RouteMap(
              watch: _watch,
              controller: _map,
              initialFit: track?.lineFrom(0) ?? [for (final s in route.stops) s.geo],
              padding: _padding,
              lines: _watch.lines,
              highlight: _picked == null ? null : _lineOf(_picked!),
            ),
          ),
          Expanded(
            flex: 5,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: track == null ? _unknown(route) : _steps(track),
            ),
          ),
          if (_watch.isApart || _watch.isStray)
            Material(
              color: context.colors.surface,
              elevation: 8,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => BackPage.open(context, _watch),
                    icon: const Icon(Icons.u_turn_left_rounded),
                    label: Text(backTitle(_watch)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The names alone, while the phone does not know the lifts themselves.
  Widget _unknown(SharedRoute route) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text(
          _watch.isLoading ? RouteS.loading : RouteS.unknown,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.soft),
        ),
      ),
      for (final (i, stop) in route.stops.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Text(
            i == 0 ? RouteS.start : stop.label,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
    ],
  );

  Widget _steps(RouteTrack track) {
    final forecast = _watch.forecast!;
    final members = _watch.membersByStep;
    final now = forecast.isDone
        ? track.plan.steps.length
        : forecast.metres > 0
        ? forecast.step
        : 0;
    Widget row(StepGroup group) {
      final (:first, :last) = group;
      final step = track.plan.steps[first];
      final isNow = first <= now && now <= last;
      final current = isNow && forecast.metres > 0;
      return _StepRow(
        key: isNow ? _current : null,
        time: last < now || current ? null : context.fmt.time(forecast.startOf(first)),
        title: step.title,
        via: step.viaTitles,
        mark: RouteMark(piste: step.piste, down: step.down, faded: last < now),
        passed: last < now,
        current: current,
        picked: group == _picked,
        members: [for (var i = first; i <= last; i++) ...?members[i]],
        onTap: () => _pick(group),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in track.plan.groups) row(group),
        _StepRow(
          time: context.fmt.time(forecast.end),
          title: forecast.isDone ? RouteS.done : RouteS.theEnd,
          mark: const SizedBox.square(dimension: 40, child: Icon(Icons.sports_score_rounded)),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    super.key,
    required this.time,
    required this.title,
    required this.mark,
    this.via = const [],
    this.passed = false,
    this.current = false,
    this.picked = false,
    this.members = const [],
    this.onTap,
  });

  /// When it begins, null once it has.
  final String? time;
  final String title;
  final Widget mark;
  final List<String> via;
  final bool passed;
  final bool current;
  final bool picked;
  final List<Member> members;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    return Material(
      color: current || picked ? colors.sunken : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(context.fmt.use24h ? 50 : 76) + 12,
                child: time != null
                    ? Text(time!, style: text.titleMedium)
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(
                          passed ? Icons.check_rounded : Icons.play_arrow_rounded,
                          semanticLabel: passed ? RouteS.passed : RouteS.now,
                          color: passed ? colors.soft : colors.ink,
                        ),
                      ),
              ),
              mark,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleMedium!.copyWith(color: passed ? colors.soft : null),
                    ),
                    if (via.isNotEmpty) Text(RouteS.via(via), style: text.bodySmall),
                  ],
                ),
              ),
              for (final m in members.take(4))
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Avatar(name: m.name, color: m.color, size: 30),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Action { change, share, stop }

class _Menu extends StatelessWidget {
  const _Menu({required this.watch, required this.route});

  final RouteWatch watch;
  final SharedRoute route;

  @override
  Widget build(BuildContext context) {
    final group = context.services.group.view.value;
    final admin = group.inGroup && (group.me?.admin ?? false);
    if (!watch.isOwn && !admin) return const SizedBox.shrink();
    return PopupMenuButton<_Action>(
      tooltip: S.more,
      onSelected: (action) => switch (action) {
        _Action.change => PlanPage.open(context, watch, change: route),
        _Action.share => _share(context),
        _Action.stop => _stop(context),
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: _Action.change, height: 60, child: Text(RouteS.change)),
        if (watch.isOwn && admin)
          PopupMenuItem(value: _Action.share, height: 60, child: Text(RouteS.share)),
        PopupMenuItem(
          value: _Action.stop,
          height: 60,
          child: Text(watch.isOwn ? RouteS.stop : RouteS.stopForAll),
        ),
      ],
    );
  }

  Future<void> _share(BuildContext context) async {
    final services = context.services;
    final done = await tellErrors(
      context,
      () => services.group.setRoute(route.name, route.stops, startAt: route.startAt ?? route.setAt),
    );
    if (!done) return;
    await services.routes.update(RouteBook(saved: services.routes.book.value.saved));
    if (context.mounted) showMessage(context, RouteS.shared);
  }

  Future<void> _stop(BuildContext context) async {
    final services = context.services;
    // The route stays among the saved ones, so there is nothing to confirm.
    if (watch.isOwn) {
      return services.routes.update(RouteBook(saved: services.routes.book.value.saved));
    }
    final sure = await confirm(
      context,
      title: RouteS.stopForAllTitle,
      text: RouteS.stopForAllText,
      action: RouteS.stopForAll,
      keep: RouteS.stopForAllKeep,
      dangerous: true,
    );
    if (sure && context.mounted) await tellErrors(context, services.group.clearRoute);
  }
}
