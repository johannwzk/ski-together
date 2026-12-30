import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../strings.dart';
import 'route_goal.dart';
import 'route_strings.dart';
import 'route_tools.dart';
import 'route_watch.dart';

/// What the next tap on the map means while a route is put together.
enum Picking { start, goal, stop }

/// Makes routes out of taps on the map. The route is there, and can be skied,
/// from the first goal on; more taps make it longer.
class RoutePicker extends ChangeNotifier {
  RoutePicker(this._watch) {
    _watch.addListener(_onRoute);
  }

  final RouteWatch _watch;

  /// Where I am, set by the map.
  Future<GeoPoint?> Function() locate = () async => null;

  Picking? _picking;
  Picking? get picking => _picking;

  /// Where to go once it is known where to start.
  RouteGoal? _waiting;
  RouteGoal? get waiting => _waiting;

  /// Chosen on the map, when there is no telling where I am.
  MapPoint? _start;

  /// Whether taps go on adding to the route until [done].
  bool _goesOn = false;
  final List<({SharedRoute? following, Picking? picking, MapPoint? start})> _before = [];

  /// The way of the route as it was last made here.
  RoutePlan? _made;
  RoutePlan? get made => _made;
  bool _busy = false;

  /// The search takes long enough to say so. Meanwhile other taps do nothing.
  final isSlow = ValueNotifier(false);
  bool _disposed = false;

  AppServices get _services => _watch.services;
  RouteStore get _routes => _services.routes;

  /// Begins a route by tapping where to go, or where to start if need be.
  Future<void> plan() async {
    done();
    _goesOn = true;
    _set(Picking.goal);
    final tools = await RouteTools.of(_services);
    if (await _begin(tools) == null && _picking == Picking.goal) _set(Picking.start);
  }

  void addStop() {
    done();
    _goesOn = true;
    _set(Picking.stop);
  }

  void changeStart() {
    done();
    _set(Picking.start);
  }

  void done() {
    _waiting = _start = null;
    _goesOn = false;
    _before.clear();
    _set(null);
  }

  /// Uses [goal] for whatever is asked for now. This and all that follow tell
  /// what went wrong, null when nothing did.
  Future<String?> pick(RouteGoal goal) => switch (_picking) {
    Picking.start => _startAt(goal),
    Picking.stop => add(goal),
    _ => routeTo(goal),
  };

  /// Makes the route from here to [goal], or first asks where to start.
  Future<String?> routeTo(RouteGoal goal) => _once((tools) async {
    final from = await _begin(tools);
    if (from == null) {
      _waiting = goal;
      _set(Picking.start);
      return null;
    }
    return _extend(tools, from, goal);
  });

  /// Goes on from the end of the route to [goal].
  Future<String?> add(RouteGoal goal) => _once((tools) async {
    final route = _watch.route;
    if (route == null) return null;
    final plan = _watch.track?.plan ?? tools.planner.fromStops(route.stops);
    if (plan == null) return RouteS.unknown;
    if (route.stops.length >= maxRouteStops) return RouteS.full;
    return _extend(tools, plan, goal, of: route);
  });

  Future<String?> _startAt(RouteGoal goal) => _once((tools) async {
    final start = goal.points.first, waiting = _waiting;
    if (waiting != null) {
      _start = start;
      final problem = await _extend(tools, tools.planner.beginAt(start), waiting);
      if (problem == null) _waiting = null;
      return problem;
    }
    if (_goesOn) {
      _remember();
      _start = start;
      _set(Picking.goal);
      return null;
    }
    final route = _watch.route;
    if (route == null) return null;
    final begun = tools.planner.beginAt(start).toStops(startLabel: RouteS.start);
    final plan = tools.planner.fromStops([...begun, ...route.stops.skip(1)]);
    if (plan == null) return S.noWay(OutOfReach.notConnected);
    await _follow(plan, route.name, of: route);
    return null;
  });

  /// Whether there is something to take back, see [undo].
  bool get canUndo =>
      _before.isNotEmpty || _picking == Picking.stop && (_watch.route?.stops.length ?? 0) > 2;

  /// Takes back the last tap, or the last stop of a route made earlier.
  Future<String?> undo() async {
    if (_before.isNotEmpty) {
      final before = _before.removeLast();
      _start = before.start;
      _set(before.picking);
      await _routes.update(_routes.book.value.follow(before.following));
      return null;
    }
    return _once((tools) async {
      final route = _watch.route!;
      final plan = tools.planner.fromStops(route.stops.sublist(0, route.stops.length - 1));
      if (plan != null) await _follow(plan, route.name, of: route);
      return null;
    });
  }

  /// One tap after the other: whoever is faster than the search taps again.
  Future<String?> _once(Future<String?> Function(RouteTools) work) async {
    if (_busy) return null;
    _busy = true;
    final slow = Timer(const Duration(milliseconds: 300), () {
      if (!_disposed) isSlow.value = true;
    });
    try {
      return await work(await RouteTools.of(_services));
    } finally {
      _busy = false;
      slow.cancel();
      if (!_disposed) isSlow.value = false;
    }
  }

  /// A route without a goal, null when it is not known where it starts.
  Future<RoutePlan?> _begin(RouteTools tools) async {
    final planner = tools.planner;
    if (_start case final start?) return planner.beginAt(start);
    final riding = RouteTools.ridingNow(_services.recorder.live.value, _services.mapData);
    if (riding != null) return planner.beginAt(MapPoint.lift(riding.lift, atTop: !riding.down));
    final at = await locate();
    const nearM = 1000.0;
    if (at == null || planner.startNear(at, maxM: nearM) == null) return null;
    return planner.begin(tools.startFrom(at));
  }

  Future<String?> _extend(
    RouteTools tools,
    RoutePlan from,
    RouteGoal goal, {
    SharedRoute? of,
  }) async {
    final plan = goal.addTo(from, tools.planner);
    if (plan == null) {
      final end = from.steps.lastOrNull?.end ?? from.start.place;
      final reach = tools.router.reachFrom(end, tools.planner.skier);
      return S.noWay(reach.outOfReach(goal.points.first.at) ?? OutOfReach.notConnected);
    }
    if (identical(plan, from)) return of == null ? S.placeHere : RouteS.endsThere;
    _remember();
    final keepsName =
        of != null && (!_watch.isOwn || _routes.book.value.saved.any((r) => r.name == of.name));
    await _follow(plan, keepsName ? of.name : goal.name, of: of);
    if (_goesOn) _set(Picking.stop);
    return null;
  }

  void _remember() {
    if (_picking != null) {
      _before.add((following: _routes.book.value.following, picking: _picking, start: _start));
    }
  }

  /// [of] is the route this one was made from, which has begun already.
  Future<void> _follow(RoutePlan plan, String name, {SharedRoute? of}) async {
    _made = plan;
    if (!_goesOn) done();
    await _routes.update(
      _routes.book.value.follow(
        SharedRoute(
          name: name,
          stops: plan.toStops(startLabel: RouteS.start),
          byMemberId: _services.group.view.value.myId ?? '',
          setAt: uiNow(),
          startAt: of == null ? null : of.startAt ?? of.setAt,
        ),
      ),
    );
  }

  void _onRoute() {
    if (_watch.route == null && _picking == Picking.stop) done();
  }

  void _set(Picking? picking) {
    _picking = picking;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _watch.removeListener(_onRoute);
    isSlow.dispose();
    super.dispose();
  }
}
