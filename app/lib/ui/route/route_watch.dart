import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../map/map_scene.dart';
import '../recording/issues.dart';
import 'route_lines.dart';
import 'route_picker.dart';
import 'route_rows.dart';
import 'route_tools.dart';

/// Follows the route of the day: who is where on it, and when they get further.
///
/// The route is the group's or an own one, whichever was set later.
class RouteWatch extends ChangeNotifier {
  RouteWatch(this.services, this.issues) {
    _sources.addListener(_update);
    services.recorder.live.addListener(_onLive);
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => _update());
    _update();
  }

  final AppServices services;
  final RecordingIssues issues;
  late final _sources = Listenable.merge([
    services.group.view,
    services.routes.book,
    services.mapData.view,
  ]);
  late final Timer _clock;
  bool _disposed = false;

  late final picker = RoutePicker(this);

  SharedRoute? _route;
  RouteTrack? _track;
  SkiMap? _triedOn;
  bool _loading = false;
  final Map<String, RouteProgress> _friends = {};
  RouteProgress? _mine;
  List<TrackLine> _lines = const [];
  double _linesFrom = 0;

  /// The active route, null when there is none.
  SharedRoute? get route => _route;

  /// The route on this phone's map, null while that is being worked out or when
  /// the map does not have it.
  RouteTrack? get track => _track;
  bool get isLoading => _loading || services.mapData.view.value.map.isEmpty;

  /// Planned on this phone and not shared.
  bool get isOwn => _route != null && identical(_route, services.routes.book.value.following);

  SharedRoute? _hidden;

  /// The group's route while it is taken off this phone's map.
  SharedRoute? get hidden => _hidden;

  SharedRoute? _covered;

  /// The group's route while an own one takes its place on this phone.
  SharedRoute? get covered => _covered;

  /// Who has the group's route, also while an own one covers it. Null for everybody.
  Set<String>? get people => (isOwn ? _covered : _route)?.people;

  /// For the map. The same list as long as nothing changes.
  List<TrackLine> get lines => _lines;

  /// The places the route goes to, and where it ends.
  List<GeoPoint> get goals => _track == null ? const [] : _goals;
  List<GeoPoint> _goals = const [];

  RouteProgress? get mine => _mine;

  /// Called once when I have come to the end of the route.
  VoidCallback? onArrived;

  /// Where the route ends, and whether it comes by there before.
  GeoPoint _end = const GeoPoint(0, 0);
  bool _passesEnd = false;

  /// Whether I came along the route and am at its end now.
  bool _isThere = false;

  /// The route [onArrived] was called for. It may be brought back after that.
  Object? _arrivedOn;
  double get _myPace => services.sessions.pace;
  GroupView get _group => services.group.view.value;

  /// Where the group is on its route, null when it has not begun or is unknown.
  GroupOnRoute? get group {
    final track = _track, view = _group;
    if (track == null || isOwn) return null;
    return groupOnRoute(
      track,
      [
        for (final m in view.others)
          if (_friends[m.id] case final progress? when _route!.isFor(m.id))
            RouteMember(m.id, progress, pace: m.position?.pace ?? 1, away: m.away),
        if (_mine case final mine?)
          RouteMember(view.myId ?? '', mine, pace: _myPace, away: view.me?.away ?? false),
      ],
      uiNow(),
      leaderId: _route!.byMemberId,
    );
  }

  RouteForecast? get groupForecast => switch (group) {
    null => null,
    final group => _forecast(group.progress, group.pace),
  };

  /// What the times on the screen follow: me as long as I ski along, else the
  /// group, else the plan.
  RouteForecast? get forecast {
    if (_track == null) return null;
    if (_mine case final mine? when mine.hasStarted && mine.isOnRoute && !isApart) {
      return _forecast(mine, _myPace);
    }
    return groupForecast ?? _forecast(null, _myPace);
  }

  RouteForecast _forecast(RouteProgress? progress, double pace) => RouteForecast(
    _track!,
    pace: pace,
    now: uiNow(),
    progress: progress,
    startAt: _route!.startAt,
  );

  /// Whether the group is on its way without me.
  bool get isApart {
    final group = this.group;
    return _mine != null && group != null && !group.memberIds.contains(_group.myId);
  }

  /// Whether I set off with the others and have lost them, or the route.
  bool get isStray {
    final mine = _mine;
    if (mine == null || !mine.hasStarted || mine.isDone) return false;
    if (group != null) return isApart && !(_group.me?.away ?? false);
    final since = mine.offSince;
    return since != null &&
        mine.offRouteM > 300 &&
        uiNow().difference(since) > const Duration(minutes: 2);
  }

  List<RouteRow> _rows = const [];

  /// The route turn by turn.
  List<RouteRow> get rows => _rows;

  /// The number of the row at [metres]. Between two, the later one.
  int rowAt(double metres) => math.max(0, _rows.lastIndexWhere((row) => row.startM <= metres + 1));

  /// Everybody known on the route with the row they are on.
  Map<int, List<Member>> get membersByRow {
    final rows = <int, List<Member>>{};
    if (_track == null || isOwn) return rows;
    for (final m in _group.group?.members ?? const <Member>[]) {
      final at = m.id == _group.myId ? _mine : _friends[m.id];
      if (at == null || !at.hasStarted || !at.isOnRoute || m.away) continue;
      if (!_route!.isFor(m.id)) continue;
      (rows[rowAt(at.metres)] ??= []).add(m);
    }
    return rows;
  }

  SharedRoute? _active() {
    Duration age(SharedRoute route) => uiNow().difference(route.startAt ?? route.setAt);
    bool isCurrent(SharedRoute route) => isForToday(route.startAt ?? route.setAt, uiNow());
    // One for tomorrow does not hide the one skied today.
    int later(SharedRoute route) => age(route) < const Duration(hours: -2) ? 1 : 0;
    final RouteBook(:following, :hidden) = services.routes.book.value;
    final groups = _group.group?.route;
    _hidden = groups != null && isCurrent(groups) && _isSame(groups.setAt, hidden) ? groups : null;
    final routes = [?following, if (_hidden == null) ?groups].where(isCurrent).toList()
      ..sort((a, b) {
        final byDay = later(a) - later(b);
        return byDay != 0 ? byDay : b.setAt.compareTo(a.setAt);
      });
    final first = routes.firstOrNull;
    _covered = identical(first, following) && routes.contains(groups) ? groups : null;
    return first;
  }

  static bool _isSame(DateTime a, DateTime? b) =>
      a.millisecondsSinceEpoch == b?.millisecondsSinceEpoch;

  /// Whether a finger that covers [reachM] around [at] means the route.
  bool isAt(GeoPoint at, double reachM) {
    for (final line in _lines) {
      if ((projectOnLine(at, line.points)?.distanceM ?? reachM) < reachM) return true;
    }
    return false;
  }

  static Object? _keyOf(SharedRoute? r) => r == null
      ? null
      : (r.name, r.setAt, r.startAt, Object.hashAll([for (final s in r.stops) (s.lat, s.lon)]));

  void _update() {
    final route = _active();
    final isNew = _keyOf(route) != _keyOf(_route);
    _route = route;
    if (isNew) {
      _track = null;
      _triedOn = null;
      _mine = null;
      _isThere = false;
      _friends.clear();
      // While a route is made longer its line stays until the new one is found.
      if (route == null) _lines = const [];
      if (route != null) unawaited(services.mapData.ensureAround(route.stops.first.geo));
    }
    if (route != null && _track == null) unawaited(_findWay(route));
    _follow();
    notifyListeners();
  }

  /// Puts the shared stops on this phone's map. Tried again whenever that grows.
  Future<void> _findWay(SharedRoute route) async {
    final map = services.mapData.view.value.map;
    if (map.isEmpty || identical(map, _triedOn)) return;
    _triedOn = map;
    _loading = true;
    final tools = await RouteTools.of(services);
    // The map may show another place by now, but a way that was found stays one.
    if (_disposed || _keyOf(route) != _keyOf(_route) || _track != null) return;
    final plan = tools.planner.fromStops(route.stops);
    if (plan == null && !identical(map, _triedOn)) return;
    _loading = false;
    if (plan == null) {
      _lines = const [];
    } else {
      final track = _track = RouteTrack(plan);
      _rows = routeRows(track);
      _end = track.placeAt(track.metres);
      final before = track.lineUntil(math.max(0, track.metres - 400));
      _passesEnd = (projectOnLine(_end, before)?.distanceM ?? double.infinity) < 150;
      _goals = [
        for (final step in plan.steps)
          if (step.isPlace || step == plan.steps.last) step.end,
      ];
      _follow();
      _draw(always: true);
    }
    notifyListeners();
  }

  void _onLive() {
    final last = services.recorder.live.value.last;
    if (_track == null || last == null) return;
    final seen = _mine?.seenAt;
    if (seen != null && last.time.difference(seen) < const Duration(seconds: 5)) return;
    _follow();
    notifyListeners();
  }

  void _follow() {
    final track = _track, route = _route;
    if (track == null || route == null) return;
    final startAt = route.startAt ?? route.setAt;
    if (!isOwn) {
      for (final m in _group.others) {
        final position = route.isFor(m.id) ? m.position : null;
        if (position == null || position.time.isBefore(startAt.subtract(_early))) continue;
        _friends[m.id] = track.locate(position, last: _friends[m.id], startAt: startAt);
      }
    }
    final live = services.recorder.live.value;
    if (live.last case final last? when !last.time.isBefore(startAt.subtract(_early))) {
      final position = LivePosition(
        lat: last.lat,
        lon: last.lon,
        speed: last.speed,
        time: last.time,
        pace: _myPace,
        activity: live.activity,
      );
      final before = _mine, mine = _mine = track.locate(position, last: before, startAt: startAt);
      if (_passesEnd) {
        _isThere = _hasRidden(live, route) && distanceM(last.geo, _end) < 120;
      } else {
        // The app may have been closed on the way. Who is there long before they can be has only
        // made a route that ends here.
        bool hadTime() =>
            last.time.difference(startAt).inSeconds > track.secondsTo(track.metres, _myPace) / 2;
        _isThere =
            mine.isDone &&
            (_isThere || (before == null ? hadTime() : before.hasStarted && !before.isDone));
      }
      _tellArrived();
    }
    _draw();
  }

  /// Whether I have taken the last lift of the route as often as it does. A round tour or a lift
  /// skied again and again comes by its end before that, which only the recording can tell apart.
  bool _hasRidden(LiveSnapshot live, SharedRoute route) {
    final lifts = [for (final step in _track!.plan.steps) ?step.lift?.id];
    if (lifts.isEmpty) return false;
    final since = route.startAt?.subtract(_early) ?? route.setAt;
    var rides = 0;
    String? before;
    for (final (i, s) in live.segments.indexed) {
      if (s.kind == SegmentKind.run) before = null;
      if (s.kind != SegmentKind.lift || s.start.isBefore(since)) continue;
      final isRiding = i == live.segments.length - 1 && live.activity.kind == ActivityKind.lift;
      // A ride may come in two parts.
      if (s.featureId == lifts.last && before != lifts.last && !isRiding) rides++;
      before = s.featureId;
    }
    return rides >= lifts.where((id) => id == lifts.last).length;
  }

  /// Not while more stops are being added to the route.
  void _tellArrived() {
    final key = _keyOf(_route);
    if (!_isThere || key == _arrivedOn || picker.picking != null) return;
    _arrivedOn = key;
    // Later, as this changes the route.
    scheduleMicrotask(() {
      if (!_disposed && _keyOf(_route) == key) onArrived?.call();
    });
  }

  /// Some set off before the time agreed on.
  static const _early = Duration(minutes: 20);

  void _draw({bool always = false}) {
    final track = _track;
    if (track == null) return;
    final from = forecast?.metres ?? 0;
    if (!always && (from - _linesFrom).abs() < 50) return;
    _linesFrom = from;
    _lines = routeLines(track, from);
  }

  @override
  void dispose() {
    _disposed = true;
    picker.dispose();
    _clock.cancel();
    _sources.removeListener(_update);
    services.recorder.live.removeListener(_onLive);
    super.dispose();
  }
}

/// Hands the route of the day down to the panel.
class RouteScope extends InheritedNotifier<RouteWatch> {
  const RouteScope({super.key, required RouteWatch watch, required super.child})
    : super(notifier: watch);

  static RouteWatch of(BuildContext context, {bool listen = true}) =>
      (listen
              ? context.dependOnInheritedWidgetOfExactType<RouteScope>()
              : context.getInheritedWidgetOfExactType<RouteScope>())!
          .notifier!;
}
