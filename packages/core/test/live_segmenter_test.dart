import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

List<Object?> valuesOf(Segment s) => [
  s.kind,
  s.startIndex,
  s.endIndex,
  s.distanceM,
  s.ascentM,
  s.descentM,
  s.maxSpeed,
  s.avgSpeed,
  s.avgSlopeDeg,
  s.maxSlopeDeg,
];

void main() {
  group('live and offline agree', () {
    for (final recorder in Recorder.values) {
      test('for days recorded ${recorder.name}', () {
        for (var seed = 1; seed <= 8; seed++) {
          final day = seed == 1 ? ordinaryDay() : randomDay(seed);
          final random = math.Random(seed);
          final hole = random.nextInt(day.states.length);
          final points = record(
            day,
            recorder,
            seed: seed,
            lost: [(hole, hole + random.nextInt(1500))],
          );

          final watched = LiveSegmenter(), unwatched = LiveSegmenter();
          for (var i = 0; i < points.length; i++) {
            watched.add(points[i]);
            unwatched.add(points[i]);
            // Looking at intermediate results must not change the outcome.
            if (i % 97 == 0) watched.segments;
          }
          final offline = [for (final s in segmentTrack(points)) valuesOf(s)];
          expect([for (final s in watched.segments) valuesOf(s)], offline, reason: 'seed $seed');
          expect([for (final s in unwatched.segments) valuesOf(s)], offline, reason: 'seed $seed');
        }
      });
    }
  });

  test('segments always cover everything recorded so far', () {
    final points = record(ordinaryDay(), Recorder.everyFourSeconds);
    final live = LiveSegmenter();
    for (var i = 0; i < points.length; i++) {
      live.add(points[i]);
      if (i < 1 || i % 50 != 0) continue;
      expect(live.segments.first.startIndex, 0);
      expect(live.current!.endIndex, i);
    }
  });

  test('activity follows within 30 s and does not flicker', () {
    for (final recorder in [Recorder.everySecond, Recorder.noBarometer, Recorder.positionsOnly]) {
      for (final seed in [1, 2, 3]) {
        final day = DayBuilder(seed: seed)
          ..rest(120)
          ..lift(1500, 450)
          ..rest(90)
          ..ski(2500, 600, speed: 10)
          ..rest(120)
          ..lift(1500, 450)
          ..rest(90)
          ..ski(2500, 600, speed: 6)
          ..rest(120);
        final live = LiveSegmenter();
        final seen = <ActivityKind>[];
        for (final p in record(day, recorder, seed: seed)) {
          live.add(p);
          seen.add(live.activity);
        }
        final reason = '${recorder.name}, seed $seed';
        for (final t in day.truth) {
          final want = switch (t.kind) {
            SegmentKind.lift => ActivityKind.lift,
            SegmentKind.run => ActivityKind.run,
            SegmentKind.rest => ActivityKind.rest,
          };
          final at = seen.indexOf(want, t.from) - t.from;
          expect(at, inInclusiveRange(0, 30), reason: '$reason: $want at ${t.from}');
        }
        var changes = 0;
        for (var i = 1; i < seen.length; i++) {
          if (seen[i] != seen[i - 1]) changes++;
        }
        expect(changes, lessThanOrEqualTo(day.truth.length + 1), reason: reason);
      }
    }
  });

  test('keeps up with a long day', () {
    final day = DayBuilder();
    while (day.states.length < 25000) {
      day
        ..queue(120)
        ..lift(1500, 400)
        ..ski(2500, 400);
    }
    final points = record(day, Recorder.everySecond);
    final live = LiveSegmenter();
    final watch = Stopwatch()..start();
    for (var i = 0; i < points.length; i++) {
      live.add(points[i]);
      if (i % 10 == 0) live.segments;
    }
    printOnFailure('${watch.elapsedMilliseconds} ms');
    // Reading 2,500 times must not look at the whole day each time.
    expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
  });
}
