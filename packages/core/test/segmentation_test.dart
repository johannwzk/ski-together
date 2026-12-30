import 'dart:io';
import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

/// "lift run run", without the rests.
String ridesOf(Iterable<SegmentKind> kinds) =>
    kinds.where((k) => k != SegmentKind.rest).map((k) => k.name).join(' ');

String kindsOf(List<Segment> segments) => ridesOf(segments.map((s) => s.kind));

/// Checks a day for every recorder and a few seeds.
void detects(
  String what,
  DayBuilder Function(DayBuilder) play, {
  Iterable<Recorder> recorders = Recorder.values,
  List<(int, int)> lost = const [],
}) {
  test(what, () {
    for (final recorder in recorders) {
      for (final seed in [1, 2, 3, 4, 5]) {
        final day = play(DayBuilder(seed: seed));
        final segments = segmentTrack(record(day, recorder, seed: seed * 7 + 1, lost: lost));
        expect(
          kindsOf(segments),
          ridesOf(day.truth.map((t) => t.kind)),
          reason: '${recorder.name}, seed $seed',
        );
      }
    }
  });
}

void main() {
  group('finds', () {
    detects(
      'a whole ordinary day',
      (d) => ordinaryDay(seed: d.random.nextInt(1000)),
      recorders: [Recorder.everySecond, Recorder.noBarometer, Recorder.positionsOnly],
    );
    detects(
      'two lifts with a short walk between them',
      (d) => d
        ..rest(60)
        ..lift(1200, 350)
        ..walk(50, heading: 120)
        ..lift(900, 300, heading: 70)
        ..rest(60)
        ..ski(1500, 350)
        ..rest(60),
    );
    detects(
      'short drag lifts',
      (d) => d
        ..queue(60)
        ..lift(400, 60, speed: 2.6)
        ..ski(450, 60, speed: 5)
        ..queue(60)
        ..lift(400, 60, speed: 2.6)
        ..ski(450, 60, speed: 5)
        ..rest(60),
    );
    detects(
      'one ride on a slow lift that stops',
      (d) => d
        ..queue(90)
        ..lift(1200, 300, speed: 2.3, stopS: 150)
        ..ski(1300, 300)
        ..rest(60),
    );
    detects(
      'one run in spite of a flat and a short uphill part',
      (d) => d
        ..rest(60)
        ..ski(900, 200, speed: 12)
        ..ski(300, 3, speed: 4, turn: 5)
        ..ski(80, -5, speed: 1.6, turn: 5)
        ..ski(900, 200, speed: 12)
        ..rest(90),
    );
    detects(
      'one run with short stops',
      (d) => d
        ..rest(60)
        ..ski(500, 100)
        ..pause(120)
        ..ski(400, 100)
        ..pause(200)
        ..ski(500, 100)
        ..rest(90),
    );
    detects(
      'two runs around a long break',
      (d) => d
        ..rest(60)
        ..ski(500, 100)
        ..rest(1500)
        ..ski(600, 150)
        ..rest(90),
    );
    detects(
      'a slow beginner',
      (d) => d
        ..rest(60)
        ..ski(900, 150, speed: 2.5, turn: 70)
        ..pause(60)
        ..ski(500, 80, speed: 3, turn: 60)
        ..rest(60),
    );
    detects(
      'a gondola ride down',
      (d) => d
        ..queue(60)
        ..lift(2000, 700)
        ..rest(600)
        ..lift(2000, -700, heading: 180)
        ..walk(100),
      recorders: [Recorder.everySecond, Recorder.noBarometer],
    );
    detects(
      'a gondola ride with GPS lost inside',
      (d) => d
        ..queue(120)
        ..lift(2000, 700)
        ..ski(2400, 600)
        ..rest(60),
      lost: [(140, 500)],
    );
    detects(
      'no run in a drive up and down the valley',
      (d) => d
        ..rest(120)
        ..drive(9000, climb: 650, speed: 12)
        ..rest(200)
        ..lift(1300, 350)
        ..ski(1500, 350)
        ..rest(400)
        ..drive(9000, climb: -500, speed: 14)
        ..drive(8000, climb: -40, speed: 20)
        ..rest(60),
    );
    detects(
      'nothing in a flight',
      (d) => d
        ..rest(200)
        ..drive(9000)
        ..rest(400)
        ..fly(3000)
        ..rest(400),
    );
    detects(
      'a run but no lift on touring skis',
      (d) => d
        ..rest(60)
        ..walk(3000, climb: 500)
        ..rest(400)
        ..ski(2600, 500, speed: 8)
        ..rest(60),
    );
  });

  group('a stop in the middle of a run', () {
    /// Skiing, [stopS] seconds in one place, skiing. In the middle of the stop
    /// the position wanders [awayM] away and back within 50 s.
    List<TrackPoint> stopping(int stopS, {double awayM = 60, double? accuracyM, int seed = 1}) {
      final day = DayBuilder(seed: seed)
        ..rest(60)
        ..ski(1200, 250);
      final from = day.states.length + stopS ~/ 2 - 25;
      day
        ..pause(stopS)
        ..ski(1200, 250)
        ..rest(60);
      return [
        for (final p in record(day, Recorder.noBarometer, seed: seed))
          if (p.time.difference(dayStart).inSeconds - from case final s when s >= 0 && s <= 50)
            TrackPoint(
              time: p.time,
              lat: p.lat + awayM * math.sin(s / 50 * math.pi) / 111195,
              lon: p.lon,
              ele: p.ele! - 30 * math.sin(s / 50 * math.pi),
              accuracy: accuracyM,
            )
          else
            p,
      ];
    }

    void expectKinds(List<TrackPoint> points, String kinds, int seed) {
      final live = LiveSegmenter();
      points.forEach(live.add);
      for (final segments in [segmentTrack(points), live.segments]) {
        expect(segments.map((s) => s.kind.name).join(' '), kinds, reason: 'seed $seed');
      }
    }

    test('ends it although the position wanders indoors', () {
      for (var seed = 1; seed <= 5; seed++) {
        for (final accuracyM in [50.0, null]) {
          final points = stopping(420, accuracyM: accuracyM, seed: seed);
          expectKinds(points, 'rest run rest run rest', seed);
          final stop = segmentTrack(points)[2];
          expect(stop.duration.inSeconds, closeTo(420, 40), reason: 'seed $seed');
        }
      }
    });

    test('does not end it when it is short', () {
      for (var seed = 1; seed <= 5; seed++) {
        expectKinds(stopping(240, accuracyM: 50, seed: seed), 'rest run rest', seed);
      }
    });

    test('does not end it when good fixes show movement', () {
      for (var seed = 1; seed <= 5; seed++) {
        expectKinds(stopping(420, accuracyM: 4, seed: seed), 'rest run rest', seed);
      }
    });

    test('does not end it for a beginner who rests every few turns', () {
      for (var seed = 1; seed <= 5; seed++) {
        final day = DayBuilder(seed: seed)..rest(60);
        for (var i = 0; i < 12; i++) {
          day
            ..ski(120, 18, speed: 3)
            ..pause(120);
        }
        day
          ..ski(120, 18, speed: 3)
          ..rest(60);
        for (final recorder in [Recorder.everySecond, Recorder.positionsOnly]) {
          expectKinds(record(day, recorder, seed: seed), 'rest run rest', seed);
        }
      }
    });
  });

  test('boundaries are close to the truth', () {
    for (final seed in [1, 2, 3]) {
      final day = ordinaryDay(seed: seed);
      final segments = segmentTrack(record(day, Recorder.everySecond, seed: seed));
      final found = segments.where((s) => s.kind != SegmentKind.rest).toList();
      final truth = day.truth.where((t) => t.kind != SegmentKind.rest).toList();
      expect(found, hasLength(truth.length));
      for (var i = 0; i < truth.length; i++) {
        expect(found[i].start.difference(dayStart).inSeconds, closeTo(truth[i].from, 30));
        expect(found[i].end.difference(dayStart).inSeconds, closeTo(truth[i].to, 30));
      }
    }
  });

  test('segments cover the track without holes', () {
    final points = record(ordinaryDay(), Recorder.afterTenMetres);
    final segments = segmentTrack(points);
    expect(segments.first.startIndex, 0);
    expect(segments.last.endIndex, points.length - 1);
    for (var i = 1; i < segments.length; i++) {
      expect(segments[i].startIndex, segments[i - 1].endIndex);
    }
  });

  test('works without elevation', () {
    final day = DayBuilder()
      ..rest(60)
      ..ski(2000, 400)
      ..rest(60);
    final points = [
      for (final p in record(day, Recorder.noBarometer))
        TrackPoint(time: p.time, lat: p.lat, lon: p.lon, speed: p.speed),
    ];
    expect(kindsOf(segmentTrack(points)), 'run');
  });

  test('survives empty, tiny and disordered input', () {
    expect(segmentTrack(const []), isEmpty);
    final points = record(ordinaryDay(), Recorder.everySecond);
    for (final n in [1, 2, 3, 8, 30]) {
      segmentTrack(points.sublist(0, n));
    }
    final standing = [for (var i = 0; i < 50; i++) points.first];
    expect(kindsOf(segmentTrack(standing)), '');
    final swapped = [
      ...points.sublist(300, 600),
      ...points.sublist(0, 300),
      ...points.sublist(600),
    ];
    expect(segmentTrack(swapped), isNotEmpty);
  });

  test('takes names from the map, also when it arrives later', () {
    final day = DayBuilder()
      ..queue(60)
      ..lift(1500, 500)
      ..rest(30)
      ..ski(1600, 450, turn: 10)
      ..rest(60);
    final points = record(day, Recorder.everySecond);
    final plain = segmentTrack(points);
    List<GeoPoint> lineOf(SegmentKind kind) {
      final s = plain.firstWhere((s) => s.kind == kind);
      return [
        for (var i = s.startIndex; i <= s.endIndex; i += 20) points[i].geo,
        points[s.endIndex].geo,
      ];
    }

    final map = SkiMap(
      areas: const [],
      lifts: [
        Lift(id: 'l', type: LiftType.chairLift, line: lineOf(SegmentKind.lift), name: 'Chair'),
      ],
      pistes: [
        Piste(id: 'p', difficulty: Difficulty.easy, line: lineOf(SegmentKind.run), name: 'Blue'),
      ],
    );
    final live = LiveSegmenter();
    points.forEach(live.add);
    expect(live.segments.any((s) => s.featureName != null), isFalse);
    live.map = map;
    for (final segments in [segmentTrack(points, map: map), live.segments]) {
      final rides = segments.where((s) => s.kind != SegmentKind.rest);
      expect(
        [for (final s in rides) (s.featureId, s.featureName)],
        [('l', 'Chair'), ('p', 'Blue')],
      );
      expect(rides.last.featureIds, ['p']);
    }
  });

  final realFile = Platform.environment['SKI_GPX'];
  test('a real day gives a believable summary', () {
    final points = parseGpx(File(realFile!).readAsStringSync()).first.points;
    final stats = computeStats(points, segmentTrack(points));
    expect(stats.runCount, greaterThan(0));
    expect(stats.liftCount, greaterThan(0));
    expect(stats.maxSpeed! * 3.6, inInclusiveRange(20, 140));
    expect(stats.avgSlopeDeg, inInclusiveRange(4, 25));
    expect(stats.totalTime, points.last.time.difference(points.first.time));
  }, skip: realFile == null ? 'set SKI_GPX to a GPX file' : false);
}
