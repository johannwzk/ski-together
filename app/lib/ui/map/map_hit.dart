import 'package:ski_core/ski_core.dart';

import 'crowds.dart';
import 'map_people.dart';
import 'map_scene.dart';
import 'place_sign.dart';

/// What was under the finger. At most one of them is set, and with a [lift] or
/// [piste] also the place [at] it.
class MapHit {
  const MapHit({
    this.person,
    this.crowd,
    this.parts = false,
    this.place,
    this.own,
    this.junction,
    this.lift,
    this.piste,
    this.at,
    this.meet = false,
  });

  final MapPerson? person;
  final MapCrowd? crowd;

  /// Nearer by, the people of [crowd] are no longer in one place.
  final bool parts;
  final SkiPlace? place;
  final OwnPlace? own;
  final Junction? junction;
  final Lift? lift;
  final Piste? piste;
  final GeoPoint? at;
  final bool meet;
}

/// Finds what a tap at [at] meant, unless it was a person, see [Markers.hitAt]. The smaller
/// wins: own places, then huts, junctions, lifts and pistes. [reachM] is the size of a
/// fingertip on the ground. What the map does not show at this [zoom] is not touched.
MapHit? hitTest(MapScene scene, GeoPoint at, double reachM, {required double zoom}) {
  // The pin stands above its place, so it reaches further.
  if (scene.meet != null && distanceM(scene.meet!, at) < reachM * 1.8) {
    return const MapHit(meet: true);
  }

  OwnPlace? own;
  var ownM = reachM;
  for (final p in scene.ownPlaces) {
    final d = distanceM(p.at, at);
    if (d < ownM) (own, ownM) = (p, d);
  }
  if (own != null) return MapHit(own: own);

  SkiPlace? place;
  var placeM = reachM * 0.8;
  for (final p in scene.skiMap.places) {
    if (zoom < (p.kind == PlaceKind.toilets ? toiletsMinZoom : placesMinZoom)) continue;
    final d = distanceM(p.point, at);
    if (d < placeM) (place, placeM) = (p, d);
  }
  if (place != null) return MapHit(place: place);

  if (zoom >= junctionsMinZoom) {
    Junction? junction;
    var junctionM = reachM * 0.8;
    for (final j in scene.junctions) {
      final d = distanceM(j.at, at);
      if (d < junctionM) (junction, junctionM) = (j, d);
    }
    if (junction != null) return MapHit(junction: junction);
  }

  Lift? lift;
  GeoPoint? onLift;
  var liftM = reachM;
  for (final l in scene.skiMap.lifts) {
    final on = projectOnLine(at, l.line);
    if (on != null && on.distanceM < liftM) (lift, onLift, liftM) = (l, on.point, on.distanceM);
  }
  Piste? piste, area;
  GeoPoint? onPiste;
  var pisteM = reachM;
  for (final p in scene.skiMap.pistes) {
    if (p.isArea) {
      if (insideRing(at, p.line)) area = p;
      continue;
    }
    final on = projectOnLine(at, p.line);
    if (on != null && on.distanceM < pisteM) (piste, onPiste, pisteM) = (p, on.point, on.distanceM);
  }
  if (lift != null && (piste == null || liftM <= pisteM + reachM * 0.25)) {
    return MapHit(lift: lift, at: onLift);
  }
  if (piste != null) return MapHit(piste: piste, at: onPiste);
  return area == null ? null : MapHit(piste: area, at: at);
}
