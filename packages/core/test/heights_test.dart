import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

/// Ground in the four cells around the place where [record] puts its days.
Heights ground(double Function(double lat, double lon) metres, {bool Function(int row)? only}) {
  final cells = <String, Uint8List>{};
  for (final key in ['449_-1', '449_0', '450_-1', '450_0']) {
    final grid = HeightGrid(key);
    for (var r = 0; r <= HeightGrid.rows; r++) {
      if (!(only?.call(r) ?? true)) continue;
      for (var c = 0; c <= grid.cols; c++) {
        grid.set(r, c, metres(grid.latOf(r), grid.lonOf(c)));
      }
    }
    cells[key] = grid.encode();
  }
  return Heights(cells);
}

/// Metres north of 45 degrees.
double north(double lat) => (lat - 45) * 111195;

/// Falls to the south, with this steepness.
Heights slope(double deg) => ground((lat, _) => 1500 + north(lat) * math.tan(deg * math.pi / 180));

void main() {
  test('heights survive packing, holes included', () {
    double hills(double lat, double lon) =>
        900 + 700 * math.sin(lat * 90) * math.cos(lon * 70) - 1200 * (lat - 44.95);
    final packed = ground(hills, only: (row) => row % 200 < 150);
    final row0 = HeightGrid('450_0');
    expect(
      packed.at(row0.latOf(20), row0.lonOf(33)),
      closeTo(hills(row0.latOf(20), row0.lonOf(33)), 0.51),
    );
    for (var i = 0; i < 200; i++) {
      final lat = 45 + i * 0.00009, lon = 0.03 + i * 0.0003;
      expect(packed.at(lat, lon), closeTo(hills(lat, lon), 1.2));
    }
    expect(packed.at(row0.latOf(170), 0.05), isNull, reason: 'a hole');
    expect(packed.at(45.15, 0.05), isNull, reason: 'a cell that is not loaded');
    // The edges between cells.
    expect(packed.at(45, 0), closeTo(hills(45, 0), 0.51));
    expect(packed.at(45.01, -0.0000001), closeTo(hills(45.01, 0), 1.2));
  });

  test('a grid covers its cell with steps of about 15 m', () {
    for (final key in ['470_104', '-393_1755', '396_-1060', '699_200']) {
      final grid = HeightGrid(key);
      expect(mapCellKey(grid.latOf(300), grid.lonOf(200)), key);
      final a = GeoPoint(grid.latOf(300), grid.lonOf(200));
      expect(distanceM(a, GeoPoint(grid.latOf(301), a.lon)), closeTo(15, 0.2));
      expect(distanceM(a, GeoPoint(a.lat, grid.lonOf(201))), closeTo(15, 0.3));
      expect(HeightGrid.decode(key, grid.encode()).at(a.lat, a.lon), isNull);
    }
  });

  test('damaged heights are no heights', () {
    final whole = (HeightGrid('450_0')..set(3, 3, 1000)).encode();
    expect(() => HeightGrid.decode('450_0', whole.sublist(0, 3)), throwsFormatException);
    expect(() => HeightGrid.decode('450_0', Uint8List(0)), throwsFormatException);
    expect(
      Heights({
        '450_0': Uint8List.fromList([99, 1, 2]),
      }).at(45.05, 0.05),
      isNull,
    );
  });

  test('a run is as steep as the ground, however bad the elevation of the phone', () {
    for (final deg in [8.0, 18.0, 30.0]) {
      final day = DayBuilder()..ski(1200, 1200 * math.tan(deg * math.pi / 180), turn: 35);
      final points = record(day, Recorder.noBarometer, eleNoiseM: 25);
      final run = trackSlope(points, heights: slope(deg));
      expect(run.avg, closeTo(deg, 1.5), reason: '$deg');
      expect(run.max, closeTo(deg, 1.5), reason: '$deg');
      final slopes = TrackProfile(points, heights: slope(deg)).slopes.where((s) => !s.isNaN);
      expect(slopes.reduce((a, b) => a + b) / slopes.length, closeTo(deg, 1.5));
      expect(liveSlopeDeg(points.sublist(60, 100), heights: slope(deg)), closeTo(deg, 4));
    }
  });

  test('a way across a steep slope is flat', () {
    final day = DayBuilder()..ski(1200, 20, turn: 5, heading: 90);
    final across = trackSlope(record(day, Recorder.noBarometer), heights: slope(30));
    expect(across.avg, lessThan(6));
  });

  test('without heights, or beside them, the elevation of the phone counts', () {
    final day = DayBuilder()..ski(1200, 1200 * math.tan(15 * math.pi / 180), turn: 10);
    final points = record(day, Recorder.everySecond);
    final far = Heights({'100_100': HeightGrid('100_100').encode()});
    final phone = trackSlope(points);
    expect(trackSlope(points, heights: far), phone);
    expect(phone.avg, closeTo(15, 2));
    expect(TrackProfile(points, heights: far).slopes.join(), TrackProfile(points).slopes.join());
  });

  test('segments take the heights of the map', () {
    final day = DayBuilder()
      ..lift(1000, 300)
      ..ski(1000, 300, turn: 10)
      ..rest(300);
    final map = SkiMap(areas: const [], lifts: const [], pistes: const [], heights: slope(22));
    final run = segmentTrack(
      record(day, Recorder.everySecond),
      map: mergeSkiMaps([map]),
    ).firstWhere((s) => s.kind == SegmentKind.run);
    expect(run.avgSlopeDeg, closeTo(22, 1.5));
  });
}
