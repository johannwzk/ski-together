import 'package:ski_core/ski_core.dart';

import 'status.dart';

/// What lies on top of the landscape, as GeoJSON for the sources of the map style. The
/// properties are those of `app/lib/ui/map/map_scene.dart`.
typedef GeoJson = Map<String, Object?>;

GeoJson collection(Iterable<GeoJson> features) => {
  'type': 'FeatureCollection',
  'features': features.toList(),
};

GeoJson point(GeoPoint p, [GeoJson properties = const {}]) => {
  'type': 'Feature',
  'properties': properties,
  'geometry': {'type': 'Point', 'coordinates': geoJsonAt(p)},
};

/// [colors] holds colour, rim and ink by difficulty.
Map<String, GeoJson> skiSources(SkiMap map, Map<String, Object?> colors) => {
  'pistes': collection(pisteFeatures(map, (d) => pisteColors(colors, d))),
  'piste-names': collection(pisteNameFeatures(map, (d) => pisteColors(colors, d))),
  'lifts': collection([
    for (final l in map.lifts)
      geoJsonLine(l.line, {
        'name': l.name ?? l.ref ?? '',
        'named': l.name != null || l.ref != null,
      }),
  ]),
  'stations': collection([
    for (final l in map.lifts) ...[point(l.bottom), point(l.top)],
  ]),
};

PisteColors pisteColors(Map<String, Object?> colors, Difficulty d) {
  final [color, casing, ink] = (colors[d.name]! as List<Object?>).cast<String>();
  return (color: color, casing: casing, ink: ink);
}

String iconOf(FriendView f) =>
    'person-${initialsOf(f.member.name)}-${f.member.color.toRadixString(16)}${f.old ? '-old' : ''}';

GeoJson peopleSource(Iterable<FriendView> friends) => collection([
  for (final f in friends)
    if (f.at case final at?)
      point(at, {
        'id': f.member.id,
        'icon': iconOf(f),
        'label': f.label,
        'order': f.member.help != null
            ? 2
            : f.old
            ? 0
            : 1,
      }),
]);

GeoJson stopsSource(List<GeoPoint> places) => collection([
  for (final (i, p) in places.indexed)
    // A place that comes again keeps its first number.
    if (places.take(i).every((q) => distanceM(p, q) > 50)) point(p, {'number': '${i + 1}'}),
]);

/// The shared route on the map: the whole way, and where each lift or piste of it begins.
({List<List<GeoPoint>> lines, List<GeoPoint> places}) drawRoute(SharedRoute route, SkiMap map) {
  const skier = SkierProfile(maxDifficulty: Difficulty.expert);
  final plan = RoutePlanner(SkiRouter(map), skier).fromStops(route.stops);
  if (plan == null) return (lines: const [], places: [for (final s in route.stops) s.geo]);
  return (
    lines: [
      for (final part in plan.parts)
        if (part.line.length > 1) roundedLine(part.line).points,
    ],
    places: [for (final step in plan.steps) step.ride.first.line.first],
  );
}

/// The points to show at the start: the largest crowd, not somebody still at home.
List<GeoPoint> crowd(List<GeoPoint> points, {double withinM = 25000}) {
  var best = const <GeoPoint>[];
  for (final p in points) {
    final near = [
      for (final q in points)
        if (distanceM(p, q) <= withinM) q,
    ];
    if (near.length > best.length) best = near;
  }
  return best;
}
