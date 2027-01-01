import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';

/// Plans routes and finds ways on the map of the moment, for the skier of the moment.
class RouteTools {
  RouteTools._(this.map, this.router, this.planner);

  final SkiMap map;
  final SkiRouter router;
  final RoutePlanner planner;

  /// Tests cannot wait for another isolate.
  @visibleForTesting
  static bool inBackground = true;

  static (SkiMap, Difficulty, double)? _key;
  static Future<RouteTools>? _tools;

  /// Takes about a second for a large area, so the last ones are kept.
  static Future<RouteTools> of(AppServices services) {
    final map = services.mapData.view.value.map;
    final me = skierOf(services);
    final key = (map, me.maxDifficulty, me.speedFactor);
    if (_key == key) return _tools!;
    _key = key;
    final input = (
      map: map,
      rides: {for (final l in map.lifts) l.id: services.mapData.liftEstimate(l).seconds},
      me: me,
    );
    return _tools = inBackground ? compute(_build, input) : SynchronousFuture(_build(input));
  }

  /// Where somebody starts who is at [at] now. High above the pistes and below
  /// a cable they are riding, so they start at its top.
  RouteStart startFrom(GeoPoint at) {
    final near = planner.startNear(at);
    if (near != null) return near;
    Lift? riding;
    var least = 80.0;
    for (final lift in map.lifts) {
      final d = projectOnLine(at, lift.line)?.distanceM ?? least;
      if (d >= least) continue;
      least = d;
      riding = lift;
    }
    return riding == null ? RouteStart(at) : RouteStart(riding.top, lift: riding, atTop: true);
  }

  /// The lift [live] is on. People also ride gondolas down.
  static ({Lift lift, bool down})? ridingNow(LiveSnapshot live, MapDataController mapData) {
    final Activity(:kind, :featureId, :since, down: goesDown) = live.activity;
    final lift = kind == ActivityKind.lift ? mapData.view.value.map.liftById[featureId] : null;
    if (lift == null) return null;
    final last = live.last;
    final down =
        goesDown ||
        last != null &&
            ridesDown(
              lift,
              last.geo,
              since == null ? null : last.time.difference(since),
              rideSeconds: mapData.liftEstimate(lift).seconds,
            );
    return (lift: lift, down: down);
  }

  static SkierProfile skierOf(AppServices services) => SkierProfile(
    maxDifficulty: services.settings.settings.value.maxDifficulty,
    speedFactor: services.sessions.pace,
  );
}

RouteTools _build(({SkiMap map, Map<String, int> rides, SkierProfile me}) input) {
  final (:map, :rides, :me) = input;
  final router = SkiRouter(map, rideSeconds: (lift) => rides[lift.id]!);
  // For the dots on the map, as long as nobody waits for it here.
  router.mapJunctions;
  return RouteTools._(map, router, RoutePlanner(router, me));
}
