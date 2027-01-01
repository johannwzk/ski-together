import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/avatar.dart';
import '../common/sheets.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'back_page.dart';
import 'remove_route.dart';
import 'route_map.dart';
import 'route_mark.dart';
import 'route_rows.dart';
import 'route_people.dart';
import 'route_strings.dart';
import 'route_warnings.dart';
import 'route_watch.dart';
import 'save_route_sheet.dart';
import 'share_route.dart';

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
  RouteRow? _picked;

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

  void _pick(RouteRow row) {
    final again = _picked == row;
    setState(() => _picked = again ? null : row);
    _fit(again ? _shown!.lineFrom(0) : row.line);
  }

  @override
  Widget build(BuildContext context) {
    final route = _watch.route;
    if (route == null) return const Scaffold();
    final track = _watch.track;
    return Scaffold(
      appBar: AppBar(
        title: Text(route.name),
        actions: [_Menu(watch: _watch)],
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
              highlight: _picked?.line,
            ),
          ),
          Expanded(
            flex: 5,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: track == null ? _unknown(route) : _steps(track),
            ),
          ),
          Material(
            color: context.colors.surface,
            elevation: 8,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: _watch.isApart || _watch.isStray
                    ? FilledButton.icon(
                        onPressed: () => BackPage.open(context, _watch),
                        icon: const Icon(Icons.u_turn_left_rounded),
                        label: Text(backTitle(_watch)),
                      )
                    : _Buttons(watch: _watch),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Who else has it, unless everybody does.
  String? get _withWhom => switch (_watch.route?.people) {
    null => null,
    final people => sharedWith(context.services.group.view.value, people),
  };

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
    final members = _watch.membersByRow;
    final rows = _watch.rows, begun = forecast.metres > 0;
    final now = forecast.isDone ? rows.length : _watch.rowAt(forecast.metres);
    final fmt = context.fmt;
    Widget lineOf(int i, RouteRow row) {
      final passed = i < now, current = i == now && begun;
      return _StepRow(
        key: i == now ? _current : null,
        time: passed || current && !row.isPlace ? null : fmt.time(forecast.timeAt(row.timeM)),
        title: row.title,
        note: row.walkM > 0 ? RouteS.onFoot('${fmt.distance(row.walkM)}') : null,
        mark: RouteMark.row(row, faded: passed),
        passed: passed,
        current: current,
        picked: row == _picked,
        members: members[i] ?? const [],
        onTap: () => _pick(row),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!begun)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  RouteS.about(
                    '${fmt.duration(forecast.end.difference(forecast.timeAt(0)))}',
                    fmt.time(forecast.end),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(color: context.colors.soft),
                ),
                if (_withWhom case final text?) ...[
                  const SizedBox(height: 4),
                  Text(
                    text,
                    style: Theme.of(context).textTheme.bodyMedium!
                        .copyWith(color: context.colors.soft),
                  ),
                ],
                RouteWarnings(track.plan),
              ],
            ),
          ),
        for (final (i, row) in rows.indexed) lineOf(i, row),
        // A place says itself that the route ends there.
        if (forecast.isDone || !rows.last.isPlace)
          _StepRow(
            time: fmt.time(forecast.end),
            title: forecast.isDone ? RouteS.done : RouteS.theEnd,
            mark: const SizedBox.square(dimension: 40, child: Icon(Icons.sports_score_rounded)),
          ),
      ],
    );
  }
}

/// Whether this phone may set the route of the whole group.
/// Make the route longer, and keep it or share it.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.watch});

  final RouteWatch watch;

  Future<void> _finish(BuildContext context) async {
    final route = watch.route!;
    final startAt = route.startAt;
    final begun = (watch.forecast?.metres ?? 0) > 0 || startAt != null && !startAt.isAfter(uiNow());
    await showSkiSheet<bool>(
      context,
      (_) => SaveRouteSheet(
        plan: watch.track!.plan,
        name: route.name,
        startedAt: begun ? startAt ?? route.setAt : null,
        people: watch.people,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.services.routes.book.value;
    final isKept = book.saved.any((r) => r.setAt == watch.route!.setAt);
    final share = maySetRoute(context);
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () {
              Navigator.pop(context);
              watch.picker.addStop();
            },
            child: FittedBox(child: Text(RouteS.addStop)),
          ),
        ),
        if (watch.isOwn && watch.track != null && (share || !isKept))
          Expanded(
            child: FilledButton(
              onPressed: () => _finish(context),
              child: FittedBox(child: Text(share ? RouteS.share : RouteS.save)),
            ),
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
    this.note,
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

  /// More about it, below its title.
  final String? note;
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
                    if (note != null) Text(note!, style: text.bodySmall),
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

enum _Action { changeStart, remove }

class _Menu extends StatelessWidget {
  const _Menu({required this.watch});

  final RouteWatch watch;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_Action>(
    tooltip: S.more,
    onSelected: (action) => switch (action) {
      _Action.changeStart => _changeStart(context),
      _Action.remove => _remove(context),
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: _Action.changeStart, height: 60, child: Text(RouteS.changeStart)),
      PopupMenuItem(
        value: _Action.remove,
        height: 60,
        child: Text(watch.isOwn || maySetRoute(context) ? RouteS.remove : RouteS.removeMine),
      ),
    ],
  );

  void _changeStart(BuildContext context) {
    Navigator.pop(context);
    watch.picker.changeStart();
  }

  Future<void> _remove(BuildContext context) async {
    final navigator = Navigator.of(context);
    if (await removeRoute(context, watch)) navigator.popUntil((route) => route.isFirst);
  }
}
