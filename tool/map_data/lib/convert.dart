import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

typedef Json = Map<String, Object?>;

/// Uses that matter to someone on downhill or touring skis. Everything else
/// (nordic, hike, sled, playground, ...) is left out.
const _pisteUses = {'downhill', 'skitour', 'connection', 'snow_park'};

/// A named downhill ski area together with the id OpenSkiMap gives it today.
({String sourceId, SkiArea area})? convertArea(Json feature) {
  final p = feature['properties'] as Json;
  final name = _text(p['name']);
  if (name == null || p['status'] != 'operating') return null;
  if (!(p['activities'] as List).contains('downhill')) return null;
  final places = p['places'] as List? ?? const [];
  return (
    sourceId: p['id'] as String,
    area: SkiArea(
      id: stableId(p),
      name: name,
      center: _center(feature['geometry'] as Json),
      country: places.isEmpty ? null : (places.first as Json)['iso3166_1Alpha2'] as String?,
    ),
  );
}

/// A lift open to skiers. [areaIds] translates OpenSkiMap's area ids into ours.
Lift? convertLift(Json feature, Map<String, String> areaIds) {
  final p = feature['properties'] as Json;
  final geometry = feature['geometry'] as Json;
  if (p['status'] != 'operating' || p['access'] == 'private') return null;
  if (geometry['type'] != 'LineString' || _onlyNordic(p)) return null;
  var line = _points(geometry['coordinates'] as List);
  if (line.length < 2) return null;

  final type = LiftType.parse(p['liftType'] as String?);
  final oneway = p['oneway'] as bool?;
  // Mappers often draw lifts from the top. Only an explicit one-way tag proves
  // that a lift really carries people down.
  if (oneway != true && _rise(line) < -3) line = line.reversed.toList();
  return Lift(
    id: stableId(p),
    type: type,
    line: line,
    name: _text(p['name']),
    ref: _text(p['ref']),
    durationS: _plausibleDuration(p['duration'] as num?, line),
    capacityPerHour: (p['capacity'] as num?)?.round(),
    occupancy: (p['occupancy'] as num?)?.round(),
    twoWay: oneway == false || (oneway == null && _usuallyTwoWay.contains(type)),
    areaIds: _areas(p, areaIds),
  );
}

const _usuallyTwoWay = {LiftType.gondola, LiftType.cableCar, LiftType.funicular, LiftType.railway};

/// A piste or ski route. [areaIds] as in [convertLift].
Piste? convertRun(Json feature, Map<String, String> areaIds) {
  final p = feature['properties'] as Json;
  final uses = (p['uses'] as List).toSet();
  if (p['status'] != 'operating' || !uses.any(_pisteUses.contains) || _onlyNordic(p)) return null;

  final geometry = feature['geometry'] as Json;
  final coordinates = geometry['coordinates'] as List;
  final isArea = geometry['type'] == 'Polygon';
  if (!isArea && geometry['type'] != 'LineString') return null;
  var line = _points(isArea ? coordinates.first as List : coordinates);
  if (line.length < 2) return null;

  final elevation = p['elevationProfile'] as Json?;
  var profile = [
    for (final h in elevation?['heights'] as List? ?? const []) (h as num).toDouble(),
  ];
  // Touring routes are drawn uphill. Nearly flat links keep their direction,
  // which may be the one they are meant to be used in.
  if (!isArea && _rise(line) > (p['oneway'] == true ? 15 : 3)) {
    line = line.reversed.toList();
    profile = profile.reversed.toList();
  }
  final difficulty = Difficulty.parse(p['difficulty'] as String?);
  final unmarkedTour = difficulty == Difficulty.unknown && uses.contains('skitour') && !uses.contains('downhill');
  return Piste(
    id: stableId(p),
    difficulty: unmarkedTour ? Difficulty.freeride : difficulty,
    line: line,
    name: _text(p['name']),
    ref: _text(p['ref']),
    grooming: _text(p['grooming']),
    isArea: isArea,
    areaIds: _areas(p, areaIds),
    profile: profile,
    profileStepM: (elevation?['resolution'] as num?)?.toDouble() ?? 25,
  );
}

/// Somewhere to eat, rest or go to the toilet, from an object of `osmium export`.
SkiPlace? convertPlace(Json feature) {
  final p = feature['properties'] as Json;
  if (p['access'] == 'private' || p['access'] == 'no') return null;
  final kind = p['tourism'] == 'alpine_hut' ? PlaceKind.hut : _placeKinds[p['amenity']];
  if (kind == null) return null;
  return SkiPlace(
    id: _exportedId(feature['id'] as String),
    kind: kind,
    point: _center(feature['geometry'] as Json),
    name: _text(p['name']),
  );
}

const _placeKinds = {
  'restaurant': PlaceKind.restaurant,
  'fast_food': PlaceKind.restaurant,
  'cafe': PlaceKind.cafe,
  'bar': PlaceKind.bar,
  'pub': PlaceKind.bar,
  'biergarten': PlaceKind.bar,
  'toilets': PlaceKind.toilets,
};

/// Osmium numbers areas `a` with twice the way's id, or twice the relation's plus one.
String _exportedId(String id) {
  if (!id.startsWith('a')) return id;
  final number = int.parse(id.substring(1));
  return '${number.isEven ? 'w' : 'r'}${number ~/ 2}';
}

/// The OpenStreetMap id (`w123`, `r123`) or else the Skimap.org id (`s123`).
///
/// OpenSkiMap's own ids are content hashes that change with every edit, but
/// recorded days and learned lift times must keep finding their lift. The
/// lowest number is taken when OpenSkiMap joined several ways into one feature.
String stableId(Json properties) {
  final ids = [
    for (final s in properties['sources'] as List? ?? const [])
      switch ((s as Json)['type']) {
        'openstreetmap' => _osmId(s['id'] as String),
        _ => (rank: 9, number: int.tryParse('${s['id']}') ?? 0, prefix: 's'),
      },
  ]..sort((a, b) => a.rank != b.rank ? a.rank - b.rank : a.number.compareTo(b.number));
  if (ids.isEmpty) return properties['id'] as String;
  return '${ids.first.prefix}${ids.first.number}';
}

({int rank, int number, String prefix}) _osmId(String id) {
  final [type, number, ...] = id.split('/');
  return (
    rank: const ['way', 'relation', 'node'].indexOf(type),
    number: int.parse(number),
    prefix: type[0],
  );
}

String? _text(Object? value) {
  final text = (value as String?)?.trim();
  return text == null || text.isEmpty ? null : text;
}

List<Json> _skiAreas(Json properties) => [
      for (final a in properties['skiAreas'] as List? ?? const []) (a as Json)['properties'] as Json,
    ];

bool _onlyNordic(Json properties) {
  final areas = _skiAreas(properties);
  return areas.isNotEmpty &&
      areas.every((a) {
        final activities = a['activities'] as List;
        return activities.isNotEmpty && !activities.contains('downhill');
      });
}

List<String> _areas(Json properties, Map<String, String> areaIds) =>
    [for (final a in _skiAreas(properties)) ?areaIds[a['id']]];

/// Drops ride times that cannot be true: a tagging mistake, for example minutes
/// entered as seconds, would spoil every arrival estimate.
int? _plausibleDuration(num? seconds, List<GeoPoint> line) {
  if (seconds == null || seconds <= 0) return null;
  final speed = lineLengthM(line) / seconds;
  return speed < 0.3 || speed > 13 ? null : seconds.round();
}

double _rise(List<GeoPoint> line) => (line.last.ele ?? 0) - (line.first.ele ?? 0);

List<GeoPoint> _points(List<Object?> coordinates) => [
      for (final c in coordinates.cast<List<Object?>>())
        GeoPoint(
          (c[1] as num).toDouble(),
          (c[0] as num).toDouble(),
          c.length > 2 ? (c[2] as num?)?.toDouble() : null,
        ),
    ];

/// Middle of the bounding box of any geometry.
GeoPoint _center(Json geometry) {
  var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
  void visit(List<Object?> c) {
    if (c.first is num) {
      final lon = (c[0] as num).toDouble(), lat = (c[1] as num).toDouble();
      south = math.min(south, lat);
      north = math.max(north, lat);
      west = math.min(west, lon);
      east = math.max(east, lon);
    } else {
      c.cast<List<Object?>>().forEach(visit);
    }
  }

  visit(geometry['coordinates'] as List<Object?>);
  return GeoPoint((south + north) / 2, (west + east) / 2);
}
