import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

/// Mistakes of phones and recording apps that once were taken for rides.
void main() {
  String ridesOf(List<Segment> segments) =>
      segments.map((s) => s.kind).where((k) => k != SegmentKind.rest).map((k) => k.name).join(' ');

  TrackPoint moved(TrackPoint p, {double north = 0, double climb = 0, double? ele}) =>
      TrackPoint(time: p.time, lat: p.lat + north / 111195, lon: p.lon, ele: ele ?? p.ele! + climb);

  int secondOf(TrackPoint p) => p.time.difference(dayStart).inSeconds;

  /// Records a day for a few seeds, damages it with [change] and hands over the
  /// points and what was found in them, offline and live.
  void check(
    DayBuilder Function(DayBuilder) play,
    TrackPoint Function(int second, TrackPoint p, List<TrackPoint> all) change,
    void Function(List<TrackPoint>, List<Segment>) expectations, {
    Recorder recorder = Recorder.everyFourSeconds,
  }) {
    for (final seed in [1, 2, 3, 4, 5]) {
      final all = record(play(DayBuilder(seed: seed)), recorder, seed: seed * 7 + 1);
      final points = [for (final p in all) change(secondOf(p), p, all)];
      expectations(points, segmentTrack(points));
      final live = LiveSegmenter();
      points.forEach(live.add);
      expectations(points, live.segments);
    }
  }

  test('a stale position far away is no lift', () {
    check(
      (d) => d
        ..rest(60)
        ..ski(1500, 300)
        ..walk(400)
        ..ski(1500, 300)
        ..rest(60),
      (s, p, _) {
        if (s >= 300 && s < 304) return moved(p, north: 7000, climb: 1500);
        // The elevation of the wrong place stays a little longer.
        return s >= 304 && s < 320 ? moved(p, climb: 1500) : p;
      },
      (points, segments) {
        expect(ridesOf(segments), isNot(contains('lift')));
        final stats = computeStats(points, segments);
        expect(stats.ascentM, lessThan(80));
        expect(stats.descentM, closeTo(600, 90));
      },
    );
  });

  test('an elevation that jumps on the spot is neither lift nor descent', () {
    for (final jump in [235.0, -180.0]) {
      check(
        (d) => d
          ..rest(60)
          ..ski(1500, 300)
          ..pause(100)
          ..ski(1500, 300)
          ..rest(60),
        (s, p, _) => s > 300 ? moved(p, climb: jump) : p,
        (points, segments) {
          expect(ridesOf(segments), 'run');
          final stats = computeStats(points, segments);
          expect(stats.ascentM, lessThan(60));
          expect(stats.descentM, closeTo(600, 80));
          // Heights above the sea stay the reported ones.
          expect(segments.last.endEle, closeTo(points.last.ele!, 15));
        },
      );
    }
  });

  test('an elevation from indoors counts nowhere', () {
    for (final guess in [-95.0, 110.0]) {
      check(
        (d) => d
          ..rest(60)
          ..ski(1500, 300)
          ..pause(300)
          ..ski(1500, 300)
          ..rest(60),
        (s, p, _) {
          // A minute after the stop until just before the next metres.
          final indoors = s > 280 && s < 480;
          final wild = s % 3 == 0 ? guess * 2 : guess + s % 7;
          return TrackPoint(
            time: p.time,
            lat: p.lat,
            lon: p.lon,
            ele: p.ele! + (indoors ? wild : 0),
            speed: p.speed,
            accuracy: indoors ? 45 + s % 30 : 3,
          );
        },
        (points, segments) {
          final good = points.where((p) => p.accuracy == 3).map((p) => p.ele!);
          final stats = computeStats(points, segments);
          expect(stats.ascentM, lessThan(60));
          expect(stats.descentM, closeTo(600, 80));
          expect(stats.maxSlopeDeg, lessThan(25));
          expect(stats.minEle, greaterThanOrEqualTo(good.reduce(math.min)));
          expect(stats.maxEle, lessThanOrEqualTo(good.reduce(math.max)));
          expect(segments.last.endEle, closeTo(points.last.ele!, 15));
        },
        recorder: Recorder.noBarometer,
      );
    }
  });

  test('an elevation that jumps while somebody skis away is no steep slope', () {
    check(
      (d) => d
        ..rest(60)
        ..ski(60, 5, speed: 5)
        ..pause(120)
        ..ski(3000, 400, speed: 13)
        ..rest(60),
      // The old elevation stays until the skis run again.
      (s, p, _) => moved(p, climb: s > 185 ? 0 : 120),
      (points, segments) {
        final stats = computeStats(points, segments);
        expect(stats.descentM, closeTo(405, 60));
        expect(stats.maxSlopeDeg, lessThan(30));
      },
    );
  });

  test('one ride although the elevation drops at the start', () {
    check(
      (d) => d
        ..rest(60)
        ..lift(20, 5, speed: 2)
        ..pause(45)
        ..lift(2300, 460)
        ..rest(60),
      (s, p, _) => s < 155 ? moved(p, climb: 40) : p,
      (_, segments) => expect(ridesOf(segments), 'lift'),
      recorder: Recorder.afterTenMetres,
    );
  });

  test('one ride on a T-bar with a bend and a flat stretch', () {
    check(
      (d) => d
        ..rest(60)
        ..lift(750, 200, speed: 3, heading: 290)
        ..lift(140, 0, speed: 3, heading: 271)
        ..lift(190, 65, speed: 3, heading: 271)
        ..rest(60),
      (_, p, _) => p,
      (_, segments) => expect(ridesOf(segments), 'lift'),
    );
  });

  test('one ride in a cable car that is fast and flat in the middle', () {
    check(
      (d) => d
        ..rest(60)
        ..lift(670, 90, speed: 7)
        ..lift(1200, 90, speed: 10)
        ..lift(340, 140, speed: 6)
        ..rest(120),
      (_, p, _) => p,
      (_, segments) => expect(ridesOf(segments), 'lift'),
    );
  });

  test('strolling through town with a wandering elevation is no run', () {
    check(
      (d) => d
        ..rest(60)
        ..walk(60, heading: 90)
        ..walk(60, heading: 270)
        ..walk(60, heading: 0)
        ..walk(60, heading: 180)
        ..rest(120),
      // Now and then a fix is some metres off, in the shade of a house.
      (s, p, _) => moved(p, north: s ~/ 12 % 3 == 0 ? 22 : 0, climb: -s * 0.25),
      (_, segments) => expect(ridesOf(segments), ''),
    );
  });

  test('short descents between long stops are one run', () {
    check(
      (d) {
        d.rest(60);
        for (var i = 0; i < 4; i++) {
          d
            ..ski(230, 45, speed: 10)
            ..pause(200);
        }
        return d;
      },
      (_, p, _) => p,
      (points, segments) {
        expect(ridesOf(segments), 'run');
        expect(computeStats(points, segments).descentM, greaterThan(140));
      },
      recorder: Recorder.afterTenMetres,
    );
  });

  test('one ride in a cable car whose height hangs or sinks for a while', () {
    for (final sinking in [0.0, 0.4]) {
      check(
        (d) => d
          ..rest(60)
          ..lift(1900, 480)
          ..rest(60),
        (s, p, all) {
          if (s < 210 || s >= 290) return p;
          final held = all.firstWhere((q) => secondOf(q) >= 210).ele!;
          return moved(p, ele: held - (s - 210) * sinking);
        },
        (_, segments) => expect(ridesOf(segments), 'lift'),
      );
    }
  });

  test('a run ends where the recording was paused for the way home', () {
    final day = DayBuilder()
      ..rest(60)
      ..ski(2000, 400)
      ..rest(20);
    final points = record(day, Recorder.everyFourSeconds);
    final last = points.last;
    points.add(
      TrackPoint(
        time: last.time.add(const Duration(minutes: 45)),
        lat: last.lat - 0.14,
        lon: last.lon,
        ele: last.ele! - 420,
      ),
    );
    final run = segmentTrack(points).singleWhere((s) => s.kind == SegmentKind.run);
    expect(run.duration.inMinutes, lessThan(6));
    expect(run.distanceM, lessThan(3000));
  });
}
