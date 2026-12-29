import 'dart:math' as math;

import 'geo.dart';
import 'models.dart';
import 'ski_map.dart';

/// Finds the lines near a place without looking at all of them.
class LineGrid {
  LineGrid(List<List<GeoPoint>> lines, {List<bool>? closed}) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (closed != null && closed[i]) {
        _addBox(line, i);
      } else {
        for (var j = 0; j < math.max(1, line.length - 1); j++) {
          _addBox(line.sublist(j, math.min(j + 2, line.length)), i);
        }
      }
    }
  }

  // About 220 m; smaller cells cost memory, larger ones return more candidates.
  static const _cellDeg = 0.002;
  static const _columns = 1 << 20;

  final _cells = <int, List<int>>{};

  void _addBox(List<GeoPoint> points, int index) {
    if (points.isEmpty) return;
    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final p in points) {
      south = math.min(south, p.lat);
      north = math.max(north, p.lat);
      west = math.min(west, p.lon);
      east = math.max(east, p.lon);
    }
    _forCells(south, north, west, east, (key) {
      final cell = _cells[key] ??= [];
      if (cell.isEmpty || cell.last != index) cell.add(index);
    });
  }

  /// Indexes of lines that may be within [radiusM] of [p]; never misses one.
  Set<int> near(GeoPoint p, double radiusM) {
    final dLat = radiusM / 111000;
    final dLon = dLat / math.max(0.05, math.cos(p.lat * math.pi / 180));
    final found = <int>{};
    _forCells(p.lat - dLat, p.lat + dLat, p.lon - dLon, p.lon + dLon, (key) {
      final cell = _cells[key];
      if (cell != null) found.addAll(cell);
    });
    return found;
  }

  static void _forCells(
    double south,
    double north,
    double west,
    double east,
    void Function(int key) visit,
  ) {
    for (var y = (south / _cellDeg).floor(); y <= (north / _cellDeg).floor(); y++) {
      for (var x = (west / _cellDeg).floor(); x <= (east / _cellDeg).floor(); x++) {
        visit(y * _columns + x);
      }
    }
  }
}

/// Spatial indexes of a map, built on first use and kept as long as the map.
class MapIndex {
  MapIndex._(SkiMap map)
    : lifts = LineGrid([for (final l in map.lifts) l.line]),
      pistes = LineGrid(
        [for (final p in map.pistes) p.line],
        closed: [for (final p in map.pistes) p.isArea],
      );

  static final _cache = Expando<MapIndex>();
  static MapIndex of(SkiMap map) => _cache[map] ??= MapIndex._(map);

  final LineGrid lifts;
  final LineGrid pistes;
}

/// Whether [p] lies inside the outline [ring].
bool insideRing(GeoPoint p, List<GeoPoint> ring) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[i], b = ring[j];
    if ((a.lat > p.lat) != (b.lat > p.lat) &&
        p.lon < (b.lon - a.lon) * (p.lat - a.lat) / (b.lat - a.lat) + a.lon) {
      inside = !inside;
    }
  }
  return inside;
}

/// Compass direction from [a] to [b] in degrees, 0 = north, clockwise.
double bearingDeg(GeoPoint a, GeoPoint b) {
  final dx = (b.lon - a.lon) * math.cos(a.lat * math.pi / 180);
  return (math.atan2(dx, b.lat - a.lat) * 180 / math.pi + 360) % 360;
}

/// Angle between two directions, 0 to 180 degrees.
double angleBetween(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// The track without points closer than [minM] to the one before, so that
/// waiting in a queue does not count more than moving. Keeps both ends.
List<GeoPoint> thinTrack(List<TrackPoint> points, double minM) => [
  for (final i in thinIndexes(points, minM)) points[i].geo,
];

/// The points that [thinTrack] keeps.
List<int> thinIndexes(List<TrackPoint> points, double minM) {
  double apart(int a, int b) =>
      haversineM(points[a].lat, points[a].lon, points[b].lat, points[b].lon);
  final out = <int>[];
  for (var i = 0; i < points.length; i++) {
    if (out.isEmpty || apart(out.last, i) >= minM) out.add(i);
  }
  final last = points.length - 1;
  if (last > 0 && points[out.last].geo != points[last].geo) {
    if (out.length > 1 && apart(out.last, last) < minM) out.removeLast();
    out.add(last);
  }
  return out;
}
