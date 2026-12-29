import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'map_server.dart';

/// The lowest zoom level kept, showing the whole region around a ski area.
const offlineMinZoom = 6;

/// How far the kept map goes beyond the outermost pistes.
const _marginM = 3000.0;

/// Nobody in a ski area is further than this from its next lift, hotels included.
const _reachM = 10000.0;

/// Largest side, for ski areas that span several valleys.
const _maxSideM = 32000.0;

// Measured with the download on the emulator, see tour.py.
const _bytesPerTile = 40000;
const _fontBytes = 10000000;

/// The ski area at [at], as far as [map] is loaded there. Between areas about
/// equally near it is the one with the most lifts.
OfflineArea? offlineAreaAt(SkiMap map, GeoPoint at) {
  final near = <String, double>{};
  final count = <String, int>{};
  for (final lift in map.lifts) {
    final d = math.min(distanceM(at, lift.bottom), distanceM(at, lift.top));
    for (final id in lift.areaIds) {
      near[id] = math.min(near[id] ?? double.infinity, d);
      count[id] = (count[id] ?? 0) + 1;
    }
  }
  final areas = [
    for (final a in map.areas)
      if ((near[a.id] ?? double.infinity) <= _reachM) a,
  ];
  if (areas.isEmpty) return null;
  final nearest = areas.map((a) => near[a.id]!).reduce(math.min);
  areas
    ..removeWhere((a) => near[a.id]! > nearest + 2000)
    ..sort((a, b) => count[b.id]!.compareTo(count[a.id]!));
  return _around(map, areas.first, at);
}

OfflineArea _around(SkiMap map, SkiArea area, GeoPoint at) {
  var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
  for (final line in [
    for (final l in map.lifts)
      if (l.areaIds.contains(area.id)) l.line,
    for (final p in map.pistes)
      if (p.areaIds.contains(area.id)) p.line,
  ]) {
    for (final p in line) {
      south = math.min(south, p.lat);
      north = math.max(north, p.lat);
      west = math.min(west, p.lon);
      east = math.max(east, p.lon);
    }
  }
  const mPerDeg = earthRadiusM * math.pi / 180;
  final mPerLon = mPerDeg * math.cos(at.lat * math.pi / 180);
  (south, north) = _side(south, north, at.lat, mPerDeg);
  (west, east) = _side(west, east, at.lon, mPerLon);
  final southWest = GeoPoint(south, west), northEast = GeoPoint(north, east);
  final bytes = _fontBytes + offlineTileCount(southWest, northEast) * _bytesPerTile;
  return OfflineArea(
    id: area.id,
    name: area.name,
    megabytes: (bytes / 1e6).round(),
    southWest: southWest,
    northEast: northEast,
  );
}

/// Adds the margin and cuts what is too long, keeping the part around [at].
(double, double) _side(double from, double to, double at, double mPerUnit) {
  final margin = _marginM / mPerUnit, max = _maxSideM / mPerUnit;
  from -= margin;
  to += margin;
  if (to - from <= max) return (from, to);
  final start = (at - max / 2).clamp(from, to - max);
  return (start, start + max);
}

/// How many tiles a download of this rectangle fetches.
int offlineTileCount(GeoPoint southWest, GeoPoint northEast) {
  var count = 0;
  for (var z = offlineMinZoom; z <= mapTilesMaxZoom; z++) {
    final n = 1 << z;
    int x(double lon) => ((lon + 180) / 360 * n).floor();
    int y(double lat) {
      final r = lat * math.pi / 180;
      return ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor();
    }

    count +=
        (x(northEast.lon) - x(southWest.lon) + 1) * (y(southWest.lat) - y(northEast.lat) + 1);
  }
  return count;
}

extension OfflineAreaPlace on OfflineArea {
  bool contains(GeoPoint p) =>
      p.lat >= southWest.lat &&
      p.lat <= northEast.lat &&
      p.lon >= southWest.lon &&
      p.lon <= northEast.lon;

  OfflineArea withBytes(int bytes) => OfflineArea(
    id: id,
    name: name,
    megabytes: (bytes / 1e6).round(),
    southWest: southWest,
    northEast: northEast,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'megabytes': megabytes,
    'bounds': [southWest.lat, southWest.lon, northEast.lat, northEast.lon],
  };
}

OfflineArea offlineAreaFromJson(Map<String, Object?> j) {
  final b = [for (final v in j['bounds']! as List) (v as num).toDouble()];
  return OfflineArea(
    id: j['id']! as String,
    name: j['name']! as String,
    megabytes: j['megabytes']! as int,
    southWest: GeoPoint(b[0], b[1]),
    northEast: GeoPoint(b[2], b[3]),
  );
}
