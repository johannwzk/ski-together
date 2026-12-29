import 'package:ski_core/ski_core.dart';

import 'status.dart';

/// What lies on top of the landscape, as GeoJSON for the sources of the map style. The
/// properties are those of `app/lib/ui/map/map_scene.dart`.
typedef GeoJson = Map<String, Object?>;

GeoJson collection(Iterable<GeoJson> features) => {
  'type': 'FeatureCollection',
  'features': features.toList(),
};

GeoJson _feature(String type, Object coordinates, GeoJson properties) => {
  'type': 'Feature',
  'properties': properties,
  'geometry': {'type': type, 'coordinates': coordinates},
};

List<double> _xy(GeoPoint p) => [p.lon, p.lat];

GeoJson point(GeoPoint p, [GeoJson properties = const {}]) => _feature('Point', _xy(p), properties);

GeoJson line(List<GeoPoint> line, [GeoJson properties = const {}]) =>
    _feature('LineString', [for (final p in line) _xy(p)], properties);

/// [colors] holds colour and rim by difficulty.
GeoJson pisteFeature(Piste p, Map<String, Object?> colors) {
  final [color, casing] = colors[p.difficulty.name]! as List<Object?>;
  final properties = {
    'color': color,
    'casing': casing,
    'marked': p.difficulty != Difficulty.freeride && p.difficulty != Difficulty.extreme,
    'ref': p.ref ?? '',
    'name': [?p.ref, if (p.name != p.ref) ?p.name].join('  '),
    'area': p.isArea,
  };
  if (!p.isArea) return line(p.line, properties);
  final ring = [for (final q in p.line) _xy(q), if (p.line.first != p.line.last) _xy(p.line.first)];
  return _feature('Polygon', [ring], properties);
}

Map<String, GeoJson> skiSources(SkiMap map, Map<String, Object?> colors) => {
  'pistes': collection([for (final p in map.pistes) pisteFeature(p, colors)]),
  'lifts': collection([
    for (final l in map.lifts)
      line(l.line, {'name': l.name ?? l.ref ?? '', 'named': l.name != null || l.ref != null}),
  ]),
  'stations': collection([
    for (final l in map.lifts) ...[point(l.bottom), point(l.top)],
  ]),
};

String iconOf(FriendView f) =>
    'person-${initialsOf(f.member.name)}-${f.member.color.toRadixString(16)}${f.old ? '-old' : ''}';

GeoJson peopleSource(Iterable<FriendView> friends) => collection([
  for (final f in friends)
    if (f.at case final at?)
      point(at, {'id': f.member.id, 'icon': iconOf(f), 'label': f.label, 'order': f.old ? 0 : 1}),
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
        if (part.line.length > 1) part.line,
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
