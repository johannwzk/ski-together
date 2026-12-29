import 'package:ski_core/ski_core.dart';

import 'map_scene.dart';
import 'place_sign.dart';

/// What was under the finger. At most one of them is set.
class MapHit {
  const MapHit({this.person, this.place, this.lift, this.piste, this.meet = false});

  final MapPerson? person;
  final SkiPlace? place;
  final Lift? lift;
  final Piste? piste;
  final bool meet;
}

/// Finds what a tap at [at] meant. People win over huts, huts over lifts, lifts
/// over pistes, because they are smaller. [reachM] is the size of a fingertip
/// on the ground. What the map does not show at this [zoom] is not touched.
MapHit? hitTest(MapScene scene, GeoPoint at, double reachM, {required double zoom}) {
  MapPerson? person;
  var best = reachM * 1.2;
  for (final p in scene.people) {
    final d = distanceM(p.at, at);
    if (d < best) (person, best) = (p, d);
  }
  if (person != null) return MapHit(person: person);
  // The pin stands above its place, so it reaches further.
  if (scene.meet != null && distanceM(scene.meet!, at) < reachM * 1.8) {
    return const MapHit(meet: true);
  }

  SkiPlace? place;
  var placeM = reachM * 0.8;
  for (final p in scene.skiMap.places) {
    if (zoom < (p.kind == PlaceKind.toilets ? toiletsMinZoom : placesMinZoom)) continue;
    final d = distanceM(p.point, at);
    if (d < placeM) (place, placeM) = (p, d);
  }
  if (place != null) return MapHit(place: place);

  Lift? lift;
  var liftM = reachM;
  for (final l in scene.skiMap.lifts) {
    final d = _distance(at, l.line, reachM);
    if (d < liftM) (lift, liftM) = (l, d);
  }
  Piste? piste;
  var pisteM = reachM;
  for (final p in scene.skiMap.pistes) {
    if (p.isArea) continue;
    final d = _distance(at, p.line, reachM);
    if (d < pisteM) (piste, pisteM) = (p, d);
  }
  if (lift != null && (piste == null || liftM <= pisteM + reachM * 0.25)) {
    return MapHit(lift: lift);
  }
  return piste == null ? null : MapHit(piste: piste);
}

double _distance(GeoPoint p, List<GeoPoint> line, double reachM) =>
    projectOnLine(p, line)?.distanceM ?? double.infinity;
