import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// A made-up slope for tests, described in metres: x east, y north of a corner
/// at 47° N, 10° E. The slope falls to the south, 0.25 m per metre of y.
GeoPoint at(double x, double y, [double? ele]) {
  final mPerDeg = earthRadiusM * math.pi / 180;
  const lat = 47.0;
  return GeoPoint(lat + y / mPerDeg, 10 + x / (mPerDeg * math.cos(lat * math.pi / 180)),
      ele ?? 1500 + y * 0.25);
}

Lift lift(String id, List<GeoPoint> line, {LiftType type = LiftType.chairLift, bool twoWay = false}) =>
    Lift(id: id, type: type, line: line, name: id, twoWay: twoWay, areaIds: const ['area']);

Piste piste(String id, List<GeoPoint> line,
        {Difficulty difficulty = Difficulty.easy, String? grooming, bool isArea = false}) =>
    Piste(
        id: id,
        difficulty: difficulty,
        line: line,
        name: id,
        grooming: grooming,
        isArea: isArea,
        areaIds: const ['area']);

const testArea = SkiArea(id: 'area', name: 'Testberg', center: GeoPoint(47, 10), country: 'AT');

SkiMap mapOf(
        {List<Lift> lifts = const [],
        List<Piste> pistes = const [],
        List<SkiPlace> places = const []}) =>
    SkiMap(areas: const [testArea], lifts: lifts, pistes: pistes, places: places);

/// A track along [line] with a fix every [stepM] and [noiseM] of random error.
List<TrackPoint> trackAlong(List<GeoPoint> line,
    {double stepM = 5, double speed = 5, double noiseM = 0, int seed = 1}) {
  final random = math.Random(seed);
  final points = <TrackPoint>[];
  final length = lineLengthM(line);
  for (var d = 0.0; d <= length; d += stepM) {
    var rest = d, i = 0;
    while (i + 2 < line.length && rest > distanceM(line[i], line[i + 1])) {
      rest -= distanceM(line[i], line[i + 1]);
      i++;
    }
    final a = line[i], b = line[i + 1], t = rest / distanceM(a, b);
    double noise() => (random.nextDouble() + random.nextDouble() - 1) * noiseM * 1.5 / 111000;
    points.add(TrackPoint(
      time: DateTime.utc(2026, 1, 1, 9).add(Duration(milliseconds: (d / speed * 1000).round())),
      lat: a.lat + (b.lat - a.lat) * t + noise(),
      lon: a.lon + (b.lon - a.lon) * t + noise() * 1.45,
      ele: a.ele! + (b.ele! - a.ele!) * t,
    ));
  }
  return points;
}
