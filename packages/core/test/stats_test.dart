import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

TrackPoint moved(TrackPoint p, double metresNorth, {double? speed}) => TrackPoint(
  time: p.time,
  lat: p.lat + metresNorth / 111195,
  lon: p.lon,
  ele: p.ele,
  speed: speed ?? p.speed,
);

void main() {
  final day = DayBuilder()
    ..rest(100)
    ..lift(1500, 450)
    ..rest(200)
    ..ski(2500, 440, speed: 10, turn: 20)
    ..rest(300);

  test('totals match the simulated day', () {
    for (final recorder in Recorder.values) {
      final points = record(day, recorder);
      final stats = computeStats(points, segmentTrack(points));
      final reason = recorder.name;
      expect((stats.runCount, stats.liftCount), (1, 1), reason: reason);
      expect(stats.ascentM, closeTo(450, 25), reason: reason);
      expect(stats.descentM, closeTo(440, 25), reason: reason);
      expect(stats.liftDistanceM, closeTo(1566, 60), reason: reason);
      expect(stats.skiDistanceM, closeTo(2538, 130), reason: reason);
      expect(stats.liftTime.inSeconds, closeTo(300, 25), reason: reason);
      expect(stats.avgSkiSpeed, closeTo(8.6, 0.7), reason: reason);
      expect(stats.maxSpeed, inInclusiveRange(10, 13.5), reason: reason);
      expect(stats.avgSlopeDeg, closeTo(10, 1.5), reason: reason);
      expect(stats.totalTime, points.last.time.difference(points.first.time), reason: reason);
    }
  });

  test('stops on the piste do not count as ski time', () {
    final stops = DayBuilder()
      ..rest(60)
      ..ski(1000, 200)
      ..pause(200)
      ..ski(1000, 200)
      ..rest(60);
    final points = record(stops, Recorder.everySecond);
    final stats = computeStats(points, segmentTrack(points));
    expect(stats.runCount, 1);
    // The skier averages 85 % of the given 9 m/s.
    expect(stats.skiTime.inSeconds, closeTo(261, 25));
  });

  test('at a steady speed on a steep piste the average is not above the maximum', () {
    final steep = DayBuilder()
      ..rest(60)
      ..ski(1500, 700)
      ..rest(60);
    final points = [
      for (final p in record(steep, Recorder.everySecond)) moved(p, 0, speed: p.speed! < 3 ? 0 : 9),
    ];
    final segments = segmentTrack(points);
    final run = segments.singleWhere((s) => s.kind == SegmentKind.run);
    expect(run.avgSpeed, lessThanOrEqualTo(run.maxSpeed!));
    final stats = computeStats(points, segments);
    expect(stats.avgSkiSpeed, lessThanOrEqualTo(stats.maxSpeed!));
  });

  test('nothing in, nothing out', () {
    final stats = computeStats(const [], const []);
    expect((stats.runCount, stats.maxSpeed, stats.maxEle), (0, null, null));
    expect(robustMaxSpeed(const []), isNull);
    expect(fastestStretch(const [], 100), isNull);
    expect(chartSeries(const []), isEmpty);
  });

  test('a GPS jump does not set a speed record', () {
    // With a position every 4 s, 60 m forward could almost be real speed.
    for (final (recorder, tolerance) in [
      (Recorder.everySecond, 1.5),
      (Recorder.positionsOnly, 1.5),
      (Recorder.afterTenMetres, 3.5),
    ]) {
      final points = record(day, recorder);
      final honest = robustMaxSpeed(points)!;
      final at = points.length ~/ 2;
      points[at] = moved(points[at], 180);
      points[at + 20] = moved(points[at + 20], -60);
      expect(robustMaxSpeed(points), closeTo(honest, tolerance), reason: recorder.name);
      expect(
        fastestStretch(points, 100)!.speed,
        lessThan(honest + tolerance),
        reason: recorder.name,
      );
    }
  });

  test('a single wrong chip speed does not set a record either', () {
    final points = record(day, Recorder.noBarometer);
    final honest = robustMaxSpeed(points)!;
    points[600] = moved(points[600], 0, speed: 60);
    expect(robustMaxSpeed(points), closeTo(honest, 1.5));
  });

  test('the fastest stretch lies in the fast part', () {
    final fast = DayBuilder()
      ..ski(1000, 100, speed: 8)
      ..ski(1000, 300, speed: 20, turn: 5)
      ..ski(1000, 100, speed: 8);
    final points = record(fast, Recorder.everySecond);
    final best = fastestStretch(points, 500)!;
    expect(best.speed, inInclusiveRange(18, 23.5));
    expect(best.startIndex, greaterThan(100));
    expect(best.endIndex, lessThan(190));
    expect(fastestStretch(points, 100)!.speed, greaterThanOrEqualTo(best.speed));
    expect(fastestStretch(points, 50000), isNull);
  });

  test('a chart is short, ordered and spans the whole day', () {
    final points = record(day, Recorder.everySecond);
    final chart = chartSeries(points, maxPoints: 200);
    expect(chart, hasLength(200));
    expect(chart.first.elapsed, Duration.zero);
    expect(chart.last.elapsed, points.last.time.difference(points.first.time));
    for (var i = 1; i < chart.length; i++) {
      expect(chart[i].distanceM, greaterThanOrEqualTo(chart[i - 1].distanceM));
      expect(chart[i].elapsed, greaterThan(chart[i - 1].elapsed));
    }
    expect(chartSeries(points.sublist(0, 5)), hasLength(5));
  });
}
