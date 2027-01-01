import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';
import 'synthetic_map.dart' show mapOf;

/// A cable of 1500 m with a bend at each of two pylons, as compass headings uphill.
const _legs = [(500.0, 0.0), (500.0, 14.0), (500.0, 34.0)];
const _rise = 250.0; // of each leg

GeoPoint _at(double x, double y, double ele) =>
    GeoPoint(45 + y / 111195, x / (111195 * math.cos(45 * math.pi / 180)), ele);

Lift _gondola({bool twoWay = true}) {
  var x = 0.0, y = 0.0, ele = 1500.0;
  final line = [_at(x, y, ele)];
  for (final (length, heading) in _legs) {
    x += math.sin(heading * math.pi / 180) * length;
    y += math.cos(heading * math.pi / 180) * length;
    line.add(_at(x, y, ele += _rise));
  }
  return Lift(id: 'cable', type: LiftType.gondola, line: line, name: 'Cable', twoWay: twoWay);
}

extension on DayBuilder {
  void up() => bentLift([for (final (length, heading) in _legs) (length, _rise, heading)]);

  void down({int stopS = 0}) => bentLift(
    [for (final (length, heading) in _legs.reversed) (length, -_rise, heading + 180)],
    speed: 3.5,
    stopS: stopS,
  );

  /// On skis under the cable.
  void skiDown({double speed = 7, double turn = 40}) {
    for (final (length, heading) in _legs.reversed) {
      ski(length, _rise, speed: speed, heading: heading + 180, turn: turn);
    }
  }
}

void main() {
  final map = mapOf(lifts: [_gondola()]);
  const lift = SegmentKind.lift, run = SegmentKind.run, rest = SegmentKind.rest;

  DayBuilder day(void Function(DayBuilder day) descend) {
    final day = DayBuilder()..rest(60);
    day.up();
    day.rest(400);
    descend(day);
    return day..rest(400);
  }

  List<Segment> segmentsOf(DayBuilder day, {Recorder recorder = Recorder.everySecond}) =>
      segmentTrack(record(day, recorder), map: map);

  for (final recorder in [
    Recorder.everySecond,
    Recorder.positionsOnly,
    Recorder.everyFourSeconds,
  ]) {
    test('a gondola down is a lift ride, recorded ${recorder.name}', () {
      final points = record(day((d) => d.down()), recorder);
      final segments = segmentTrack(points, map: map);
      expect([for (final s in segments) s.kind], [rest, lift, rest, lift, rest]);
      final [_, up, _, down, _] = segments;
      expect((up.isRideDown, down.isRideDown), (false, true));
      expect(down.featureName, 'Cable');
      expect(down.maxSlopeDeg, isNull);

      final stats = computeStats(points, segments);
      expect((stats.runCount, stats.liftCount), (0, 2));
      expect(stats.descentM, 0);
      expect(stats.ascentM, closeTo(3 * _rise, 40));
      expect(stats.maxSpeed, isNull);
    });
  }

  test('also when it stops on the way', () {
    final kinds = [for (final s in segmentsOf(day((d) => d.down(stopS: 90)))) s.kind];
    expect(kinds, [rest, lift, rest, lift, rest]);
  });

  for (final (speed, turn) in [(3.5, 40.0), (5.0, 30.0), (7.0, 40.0), (9.0, 20.0), (12.0, 8.0)]) {
    test('skiing under its cable stays a run, $speed m/s with turns of $turn°', () {
      final segments = segmentsOf(day((d) => d.skiDown(speed: speed, turn: turn)));
      expect([for (final s in segments) s.kind], [rest, lift, rest, run, rest]);
    });
  }

  test('live it is a lift ride after two minutes, and a run never is', () {
    for (final onSkis in [false, true]) {
      final built = day((d) => onSkis ? d.skiDown() : d.down());
      final points = record(built, Recorder.everySecond);
      final way = built.truth[built.truth.length - 2];
      final live = LiveSegmenter(map: map);
      for (final (i, p) in points.indexed) {
        live.add(p);
        if (i < way.from + 120 || i > way.to - 20) continue;
        expect(live.activity, onSkis ? ActivityKind.run : ActivityKind.lift, reason: '$i');
        if (i % 20 == 0) expect(live.current!.isRideDown, !onSkis);
      }
      expect(
        [for (final s in live.segments) (s.kind, s.startIndex)],
        [for (final s in segmentTrack(points, map: map)) (s.kind, s.startIndex)],
      );
    }
  });

  test('a day that goes on is read in one go like point by point', () {
    final built = day((d) => d.down());
    final points = record(built, Recorder.everySecond);
    final way = built.truth[built.truth.length - 2];
    for (final until in [way.from + 20, way.from + 300, way.to - 30, points.length]) {
      final soFar = points.sublist(0, until);
      final quick = LiveSegmenter(map: map)..addAll(soFar);
      final slow = LiveSegmenter(map: map);
      soFar.forEach(slow.add);
      expect(quick.activity, slow.activity, reason: '$until');
      expect(
        [for (final s in quick.segments) (s.kind, s.startIndex, s.endIndex, s.isRideDown)],
        [for (final s in slow.segments) (s.kind, s.startIndex, s.endIndex, s.isRideDown)],
      );
    }
  });
}
