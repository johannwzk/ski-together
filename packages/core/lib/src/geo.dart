import 'dart:math' as math;

const double earthRadiusM = 6371008.8;

double _rad(double deg) => deg * math.pi / 180.0;

/// A place on earth. [ele] is metres above sea level, null when unknown.
class GeoPoint {
  const GeoPoint(this.lat, this.lon, [this.ele]);

  final double lat;
  final double lon;
  final double? ele;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lon == lon && other.ele == ele;

  @override
  int get hashCode => Object.hash(lat, lon, ele);

  @override
  String toString() => 'GeoPoint($lat, $lon, $ele)';
}

/// Great-circle distance in metres, ignoring elevation.
double haversineM(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadiusM * math.asin(math.min(1.0, math.sqrt(a)));
}

double distanceM(GeoPoint a, GeoPoint b) => haversineM(a.lat, a.lon, b.lat, b.lon);

/// Where a point lands when projected on a line.
class LineProjection {
  const LineProjection({
    required this.distanceM,
    required this.alongM,
    required this.lengthM,
    required this.segmentIndex,
    required this.point,
  });

  /// Distance from the point to the closest place on the line.
  final double distanceM;

  /// Distance from the start of the line to that closest place.
  final double alongM;

  /// Total length of the line.
  final double lengthM;

  /// Index of the line's segment that holds the closest place.
  final int segmentIndex;

  /// The closest place itself, with elevation interpolated when known.
  final GeoPoint point;

  /// 0 at the start of the line, 1 at its end.
  double get fraction => lengthM <= 0 ? 0 : (alongM / lengthM).clamp(0.0, 1.0);
}

/// Projects [p] on [line] (flat-earth approximation, exact enough for lifts and
/// pistes of a few kilometres). Returns null for a line with no points.
LineProjection? projectOnLine(GeoPoint p, List<GeoPoint> line) {
  if (line.isEmpty) return null;
  final cosLat = math.cos(_rad(p.lat));
  final mPerDeg = _rad(1) * earthRadiusM;
  double x(GeoPoint g) => (g.lon - p.lon) * cosLat * mPerDeg;
  double y(GeoPoint g) => (g.lat - p.lat) * mPerDeg;

  var best = double.infinity;
  var bestAlong = 0.0;
  var bestIndex = 0;
  var bestPoint = line.first;
  var along = 0.0;
  if (line.length == 1) {
    best = distanceM(p, line.first);
  }
  for (var i = 0; i + 1 < line.length; i++) {
    final a = line[i], b = line[i + 1];
    final ax = x(a), ay = y(a), dx = x(b) - ax, dy = y(b) - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
    final px = ax + t * dx, py = ay + t * dy;
    final d = math.sqrt(px * px + py * py);
    final len = math.sqrt(len2);
    if (d < best) {
      best = d;
      bestAlong = along + t * len;
      bestIndex = i;
      final ea = a.ele, eb = b.ele;
      bestPoint = GeoPoint(
        a.lat + (b.lat - a.lat) * t,
        a.lon + (b.lon - a.lon) * t,
        ea == null || eb == null ? null : ea + (eb - ea) * t,
      );
    }
    along += len;
  }
  return LineProjection(
    distanceM: best,
    alongM: bestAlong,
    lengthM: along,
    segmentIndex: bestIndex,
    point: bestPoint,
  );
}

double lineLengthM(List<GeoPoint> line) {
  var sum = 0.0;
  for (var i = 0; i + 1 < line.length; i++) {
    sum += distanceM(line[i], line[i + 1]);
  }
  return sum;
}
