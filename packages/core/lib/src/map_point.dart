import 'dart:math' as math;

import 'geo.dart';
import 'junctions.dart';
import 'network.dart';
import 'ski_map.dart';
import 'spatial.dart';

/// What a place on the map is.
enum MapPointKind {
  station,

  /// A hut or the like.
  place,
  junction,
  piste,

  /// Under a lift.
  lift,

  /// Anywhere else: a pin, a person, a meeting point.
  free,
}

/// A place to start from or to go to.
class MapPoint {
  const MapPoint(this.at, {this.label = ''})
      : kind = MapPointKind.free,
        lift = null,
        atTop = false,
        piste = null,
        skiPlace = null,
        nearJunction = null;

  MapPoint.place(SkiPlace this.skiPlace)
      : kind = MapPointKind.place,
        at = skiPlace.point,
        label = skiPlace.name ?? '',
        lift = null,
        atTop = false,
        piste = null,
        nearJunction = null;

  MapPoint.junction(Junction this.nearJunction)
      : kind = MapPointKind.junction,
        at = nearJunction.at,
        label = nearJunction.label,
        lift = null,
        atTop = false,
        piste = null,
        skiPlace = null;

  /// A station of [lift].
  MapPoint.lift(Lift this.lift, {this.atTop = false})
      : kind = MapPointKind.station,
        at = atTop ? lift.top : lift.bottom,
        label = lift.name ?? lift.ref ?? '',
        piste = null,
        skiPlace = null,
        nearJunction = null;

  MapPoint.onLift(Lift this.lift, this.at)
      : kind = MapPointKind.lift,
        label = lift.name ?? lift.ref ?? '',
        atTop = false,
        piste = null,
        skiPlace = null,
        nearJunction = null;

  MapPoint.piste(Piste this.piste, this.at, {Junction? near})
      : kind = MapPointKind.piste,
        nearJunction = near,
        label = piste.label ?? '',
        lift = null,
        atTop = false,
        skiPlace = null;

  final MapPointKind kind;

  /// Exactly on the line of a lift or piste, or anywhere inside a piste drawn as
  /// an area.
  final GeoPoint at;

  /// What it is called, empty when the map does not say.
  final String label;
  final Lift? lift;

  /// Which station of [lift].
  final bool atTop;
  final Piste? piste;
  final SkiPlace? skiPlace;

  /// The junction itself, or one close to this point of [piste].
  final Junction? nearJunction;

  /// What a way to here should arrive on, see [RouteReach.routeTo].
  List<Piste> get pistes => switch (kind) {
        MapPointKind.piste => [piste!],
        MapPointKind.junction => nearJunction!.pistes,
        _ => const [],
      };
}

/// What lies within [reachM] of [tap], see [SkiRouter.pointAt].
MapPoint findPointAt(SkiNetwork net, List<Junction> junctions, GeoPoint tap,
    {required double reachM, required double junctionM}) {
  final map = net.map, index = MapIndex.of(map);

  MapPoint? onLine;
  var lineM = reachM;
  for (final p in index.pistes.near(tap, reachM)) {
    if (map.pistes[p].isArea) continue;
    final near = projectOnLine(tap, map.pistes[p].line);
    if (near == null || near.distanceM > lineM) continue;
    lineM = near.distanceM;
    onLine = MapPoint.piste(map.pistes[p], near.point);
  }
  for (final i in index.lifts.near(tap, reachM)) {
    final near = projectOnLine(tap, map.lifts[i].line);
    // Under a lift one more often means the piste.
    if (near == null || near.distanceM > lineM * 0.8) continue;
    lineM = near.distanceM;
    onLine = MapPoint.onLift(map.lifts[i], near.point);
  }

  // Places are smaller than the lines around them and more likely meant.
  MapPoint? place;
  var placeM = math.min(reachM, lineM + reachM / 2);
  void offer(GeoPoint at, MapPoint Function() point) {
    final metres = distanceM(tap, at);
    if (metres > placeM) return;
    placeM = metres;
    place = point();
  }

  for (final lift in map.lifts) {
    offer(lift.bottom, () => MapPoint.lift(lift));
    offer(lift.top, () => MapPoint.lift(lift, atTop: true));
  }
  for (final p in map.places) {
    offer(p.point, () => MapPoint.place(p));
  }
  Junction? junction;
  var toJunctionM = junctionM;
  for (final j in junctions) {
    final metres = distanceM(tap, j.at);
    if (metres > toJunctionM) continue;
    toJunctionM = metres;
    junction = j;
  }
  if (junction != null && toJunctionM <= placeM) place = MapPoint.junction(junction);
  if (place case final place?) return place;

  if (onLine != null) {
    return onLine.piste == null
        ? onLine
        : MapPoint.piste(onLine.piste!, onLine.at, near: junction);
  }
  for (final p in index.pistes.near(tap, 1)) {
    if (map.pistes[p].isArea && insideRing(tap, map.pistes[p].line)) {
      return MapPoint.piste(map.pistes[p], net.grounded(tap), near: junction);
    }
  }
  return MapPoint(tap);
}
