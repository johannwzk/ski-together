import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

double dropFor(double length, double deg) => length * math.tan(deg * math.pi / 180);

Piste piste({List<GeoPoint> line = const [], List<double> profile = const [], double step = 0}) =>
    Piste(id: 'p', difficulty: Difficulty.easy, line: line, profile: profile, profileStepM: step);

void main() {
  test('live slope is close to the real one', () {
    for (final (recorder, tolerance) in [
      (Recorder.everySecond, 2.5),
      (Recorder.noBarometer, 6.0),
    ]) {
      for (final deg in [6.0, 14.0, 25.0]) {
        final day = DayBuilder()..ski(1500, dropFor(1500, deg), turn: 10);
        final points = record(day, recorder);
        final errors = [
          for (var i = 40; i < points.length; i += 10)
            (liveSlopeDeg(points.sublist(i - 40, i))! - deg).abs(),
        ]..sort();
        expect(
          errors[errors.length * 9 ~/ 10],
          lessThan(tolerance),
          reason: '${recorder.name} $deg',
        );
      }
    }
  });

  test('live slope is negative uphill and unknown while standing', () {
    final up = DayBuilder()..lift(400, 100);
    expect(liveSlopeDeg(record(up, Recorder.everySecond)), closeTo(-14, 3));
    final still = DayBuilder()..rest(60);
    expect(liveSlopeDeg(record(still, Recorder.everySecond)), isNull);
    expect(liveSlopeDeg(const []), isNull);
  });

  test('a run knows its average and its steep part', () {
    final day = DayBuilder()
      ..ski(900, dropFor(900, 10), turn: 10)
      ..ski(300, dropFor(300, 25), turn: 10)
      ..ski(900, dropFor(900, 10), turn: 10);
    for (final recorder in Recorder.values) {
      final slope = trackSlope(record(day, recorder));
      expect(slope.avg, closeTo(12, 2), reason: recorder.name);
      expect(slope.max, closeTo(25, 5), reason: recorder.name);
    }
    expect(trackSlope(const []), (avg: null, max: null));
  });

  test('piste profile from sampled elevations', () {
    final slope = pisteSlope(
      piste(
        profile: [
          for (var i = 0; i <= 20; i++) 2000.0 - i * 5,
          for (var i = 1; i <= 10; i++) 1900.0 - i * 10,
        ],
        step: 25,
      ),
    )!;
    expect(slope.stepsDeg, hasLength(30));
    expect(slope.stepsDeg.first, closeTo(11.3, 0.1));
    expect(slope.maxDeg, closeTo(21.8, 0.1));
    expect(slope.avgDeg, closeTo(14.9, 0.1));
  });

  test('piste profile from the line, or none at all', () {
    const top = GeoPoint(45.01, 0, 1700), bottom = GeoPoint(45, 0, 1500);
    expect(pisteSlope(piste(line: const [top, bottom]))!.avgDeg, closeTo(10.2, 0.3));
    expect(pisteSlope(piste(line: const [GeoPoint(45.01, 0), GeoPoint(45, 0)])), isNull);
  });
}
