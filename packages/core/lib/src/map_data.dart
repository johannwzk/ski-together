import 'dart:math' as math;

import 'geo.dart';
import 'heights.dart';
import 'ski_map.dart';

/// Version of the format written by [encodeSkiMap].
const int mapFormatVersion = 1;

/// Edge length of a map cell in degrees.
const double mapCellDeg = 0.1;

const int _cellsPerDeg = 10;

/// Name of the cell that contains a place; also its file name on the map server.
String mapCellKey(double lat, double lon) =>
    '${(lat * _cellsPerDeg).floor()}_${(lon * _cellsPerDeg).floor()}';

/// Cells within [radiusM] of [p], nearest first.
List<String> mapCellsAround(GeoPoint p, {double radiusM = 12000}) {
  final mPerDeg = earthRadiusM * math.pi / 180;
  final dLat = radiusM / mPerDeg;
  final dLon = dLat / math.max(0.05, math.cos(p.lat * math.pi / 180));
  final cells = <String, double>{};
  for (var y = ((p.lat - dLat) * _cellsPerDeg).floor(); y <= (p.lat + dLat) * _cellsPerDeg; y++) {
    for (var x = ((p.lon - dLon) * _cellsPerDeg).floor(); x <= (p.lon + dLon) * _cellsPerDeg; x++) {
      final nearLat = p.lat.clamp(y / _cellsPerDeg, (y + 1) / _cellsPerDeg);
      final nearLon = p.lon.clamp(x / _cellsPerDeg, (x + 1) / _cellsPerDeg);
      final d = haversineM(p.lat, p.lon, nearLat, nearLon);
      if (d <= radiusM) cells['${y}_$x'] = d;
    }
  }
  return cells.keys.toList()..sort((a, b) => cells[a]!.compareTo(cells[b]!));
}

/// Every cell that [line] touches.
Set<String> mapCellsOfLine(List<GeoPoint> line) {
  final cells = {for (final p in line) mapCellKey(p.lat, p.lon)};
  for (var i = 0; i + 1 < line.length; i++) {
    final a = line[i], b = line[i + 1];
    final steps = (math.max((b.lat - a.lat).abs(), (b.lon - a.lon).abs()) / (mapCellDeg / 100)).ceil();
    for (var s = 1; s < steps; s++) {
      final t = s / steps;
      cells.add(mapCellKey(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t));
    }
  }
  return cells;
}

/// Compact JSON of a map: short keys, defaults left out, geometry as delta
/// strings with five decimals (about 1 m) and elevations in decimetres.
Map<String, Object?> encodeSkiMap(SkiMap map) => {
      'v': mapFormatVersion,
      'areas': [for (final a in map.areas) encodeSkiArea(a)],
      'lifts': [for (final l in map.lifts) encodeLift(l)],
      'pistes': [for (final p in map.pistes) encodePiste(p)],
      if (map.places.isNotEmpty) 'places': [for (final p in map.places) encodePlace(p)],
    };

/// Reads [encodeSkiMap]. Throws a [FormatException] for another format version.
SkiMap decodeSkiMap(Map<String, Object?> json) {
  if (json['v'] != mapFormatVersion) {
    throw FormatException('Unsupported map format: ${json['v']}');
  }
  return SkiMap(
    areas: decodeSkiAreas(json),
    lifts: [for (final l in _list(json['lifts'])) _decodeLift(l as Map<String, Object?>)],
    pistes: [for (final p in _list(json['pistes'])) _decodePiste(p as Map<String, Object?>)],
    places: [for (final p in _list(json['places'])) ?_decodePlace(p as List<Object?>)],
  );
}

/// Reads the `areas` list, which `areas.json` and every cell file share.
List<SkiArea> decodeSkiAreas(Map<String, Object?> json) => [
      for (final a in _list(json['areas']).cast<List<Object?>>())
        SkiArea(
          id: a[0] as String,
          name: a[1] as String,
          center: GeoPoint((a[2] as num).toDouble(), (a[3] as num).toDouble()),
          country: a.length > 4 ? a[4] as String? : null,
        ),
    ];

/// One area as `[id, name, lat, lon, country?]`.
List<Object?> encodeSkiArea(SkiArea a) =>
    [a.id, a.name, _round(a.center.lat, 1e5), _round(a.center.lon, 1e5), ?a.country];

/// One lift as in the `lifts` list of [encodeSkiMap].
Map<String, Object?> encodeLift(Lift l) => {
      'i': l.id,
      't': l.type.code,
      'n': ?l.name,
      'r': ?l.ref,
      's': ?l.durationS,
      'c': ?l.capacityPerHour,
      'o': ?l.occupancy,
      if (l.twoWay) 'w': 1,
      if (l.areaIds.isNotEmpty) 'a': l.areaIds,
      ..._encodeLine(l.line),
    };

/// One piste as in the `pistes` list of [encodeSkiMap].
Map<String, Object?> encodePiste(Piste p) => {
      'i': p.id,
      if (p.difficulty != Difficulty.unknown) 'd': p.difficulty.index,
      'n': ?p.name,
      'r': ?p.ref,
      'm': ?p.grooming,
      if (p.isArea) 'p': 1,
      if (p.areaIds.isNotEmpty) 'a': p.areaIds,
      ..._encodeLine(p.line),
      if (p.profile.isNotEmpty) ...{
        'h': _packInts(_deltas([for (final e in p.profile) (e * 10).round()])),
        'hs': _round(p.profileStepM, 100),
      },
    };

/// One place as in the `places` list of [encodeSkiMap]:
/// `[id, kind, lat, lon, elevation?, name?]`.
List<Object?> encodePlace(SkiPlace p) => [
      p.id,
      p.kind.name,
      _round(p.point.lat, 1e5),
      _round(p.point.lon, 1e5),
      if (p.point.ele != null || p.name != null) p.point.ele?.round(),
      ?p.name,
    ];

/// Joins cells into one map. Features that several cells contain appear once.
SkiMap mergeSkiMaps(Iterable<SkiMap> maps) => SkiMap(
      areas: {for (final m in maps) for (final a in m.areas) a.id: a}.values.toList(),
      lifts: {for (final m in maps) for (final l in m.lifts) l.id: l}.values.toList(),
      pistes: {for (final m in maps) for (final p in m.pistes) p.id: p}.values.toList(),
      places: {for (final m in maps) for (final p in m.places) p.id: p}.values.toList(),
      heights: Heights.merge([for (final m in maps) m.heights]),
    );

Lift _decodeLift(Map<String, Object?> j) => Lift(
      id: j['i'] as String,
      type: LiftType.parse(j['t'] as String?),
      line: _decodeLine(j),
      name: j['n'] as String?,
      ref: j['r'] as String?,
      durationS: j['s'] as int?,
      capacityPerHour: j['c'] as int?,
      occupancy: j['o'] as int?,
      twoWay: j['w'] == 1,
      areaIds: _list(j['a']).cast<String>(),
    );

Piste _decodePiste(Map<String, Object?> j) {
  final heights = j['h'] as String?;
  return Piste(
    id: j['i'] as String,
    difficulty: Difficulty.values[j['d'] as int? ?? Difficulty.unknown.index],
    line: _decodeLine(j),
    name: j['n'] as String?,
    ref: j['r'] as String?,
    grooming: j['m'] as String?,
    isArea: j['p'] == 1,
    areaIds: _list(j['a']).cast<String>(),
    profile: heights == null ? const [] : [for (final h in _sums(_unpackInts(heights))) h / 10],
    profileStepM: (j['hs'] as num?)?.toDouble() ?? 25,
  );
}

/// Null for a kind that only newer versions know.
SkiPlace? _decodePlace(List<Object?> j) {
  final kind = PlaceKind.parse(j[1] as String?);
  if (kind == null) return null;
  double? number(int i) => i < j.length ? (j[i] as num?)?.toDouble() : null;
  return SkiPlace(
    id: j[0] as String,
    kind: kind,
    point: GeoPoint(number(2)!, number(3)!, number(4)),
    name: j.length > 5 ? j[5] as String? : null,
  );
}

List<Object?> _list(Object? value) => value as List<Object?>? ?? const [];

double _round(double value, double factor) => (value * factor).round() / factor;

/// `g`: positions, `e`: elevations. A line with a gap in its elevations is
/// stored without any, since the format has no "unknown" height.
Map<String, Object?> _encodeLine(List<GeoPoint> line) {
  final lats = _deltas([for (final p in line) (p.lat * 1e5).round()]);
  final lons = _deltas([for (final p in line) (p.lon * 1e5).round()]);
  return {
    'g': _packInts([for (var i = 0; i < line.length; i++) ...[lats[i], lons[i]]]),
    if (line.isNotEmpty && line.every((p) => p.ele != null))
      'e': _packInts(_deltas([for (final p in line) (p.ele! * 10).round()])),
  };
}

List<GeoPoint> _decodeLine(Map<String, Object?> j) {
  final deltas = _unpackInts(j['g'] as String);
  final packedEles = j['e'] as String?;
  final eles = packedEles == null ? null : _sums(_unpackInts(packedEles));
  final line = <GeoPoint>[];
  var lat = 0, lon = 0;
  for (var i = 0; i + 1 < deltas.length; i += 2) {
    lat += deltas[i];
    lon += deltas[i + 1];
    line.add(GeoPoint(lat / 1e5, lon / 1e5, eles == null ? null : eles[i ~/ 2] / 10));
  }
  return line;
}

/// Positions as in the cells, without elevations.
String packLine(List<GeoPoint> line) => _encodeLine([for (final p in line) GeoPoint(p.lat, p.lon)])['g']! as String;

/// The line that [packLine] packed. Throws a [FormatException] for anything else.
List<GeoPoint> unpackLine(String packed) => _decodeLine({'g': packed});

List<int> _deltas(List<int> values) =>
    [for (var i = 0; i < values.length; i++) i == 0 ? values[0] : values[i] - values[i - 1]];

List<int> _sums(List<int> deltas) {
  var sum = 0;
  return [for (final d in deltas) sum += d];
}

// Signed integers as base-32 digits, lowest first; the sixth bit says "more
// follows". Unlike Google's polyline format this needs no JSON escapes.
const _digits = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
final _digitValues = () {
  final values = List.filled(128, -1);
  for (var i = 0; i < _digits.length; i++) {
    values[_digits.codeUnitAt(i)] = i;
  }
  return values;
}();

String _packInts(List<int> values) {
  final out = StringBuffer();
  for (final v in values) {
    var rest = v < 0 ? -2 * v - 1 : 2 * v;
    while (rest >= 32) {
      out.write(_digits[32 + rest % 32]);
      rest ~/= 32;
    }
    out.write(_digits[rest]);
  }
  return out.toString();
}

List<int> _unpackInts(String text) {
  final values = <int>[];
  var value = 0, scale = 1;
  for (final unit in text.codeUnits) {
    final digit = unit < 128 ? _digitValues[unit] : -1;
    if (digit < 0) throw const FormatException('Damaged map geometry');
    value += (digit % 32) * scale;
    if (digit >= 32) {
      scale *= 32;
    } else {
      values.add(value.isOdd ? -(value + 1) ~/ 2 : value ~/ 2);
      value = 0;
      scale = 1;
    }
  }
  return values;
}
