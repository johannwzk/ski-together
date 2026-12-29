import 'package:ski_core/ski_core.dart';
import 'package:ski_core/src/track_math.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

typedef Sensor = double Function(int s, List<double> truth);

/// [points] with the pressure as [sensor] reports it at a second of the day,
/// given what it should have reported.
List<TrackPoint> withPressure(List<TrackPoint> points, Sensor sensor) {
  final truth = [for (final p in points) p.pressure!];
  return [
    for (final (s, p) in points.indexed)
      TrackPoint(
        time: p.time,
        lat: p.lat,
        lon: p.lon,
        ele: p.ele,
        speed: p.speed,
        accuracy: p.accuracy,
        pressure: sensor(s, truth),
      ),
  ];
}

DayBuilder twoRuns() => DayBuilder()
  ..rest(200)
  ..lift(1800, 500)
  ..rest(120)
  ..ski(2500, 480)
  ..rest(200)
  ..lift(1800, 500)
  ..rest(120)
  ..ski(2500, 480)
  ..rest(200);

void main() {
  final sensors = <String, Sensor>{
    'always reports the same': (_, _) => 1013.25,
    'hangs from the first run on': (s, truth) => truth[s < 700 ? s : 700],
    'hangs for one run and lift': (s, truth) => truth[s > 650 && s < 1500 ? 650 : s],
    'feels little in a tight case': (s, truth) => 850 + (truth[s] - 850) * 0.1,
  };
  for (final MapEntry(key: name, value: sensor) in sensors.entries) {
    test('a barometer that $name does not flatten the day', () {
      for (var seed = 1; seed <= 4; seed++) {
        final points = withPressure(record(twoRuns(), Recorder.everySecond, seed: seed), sensor);
        final segments = segmentTrack(points);
        final stats = computeStats(points, segments);
        final reason = 'seed $seed';
        expect((stats.runCount, stats.liftCount), (2, 2), reason: reason);
        expect(stats.ascentM, closeTo(1000, 60), reason: reason);
        expect(stats.descentM, closeTo(960, 60), reason: reason);

        final live = LiveSegmenter();
        points.forEach(live.add);
        expect(
          [for (final s in live.segments) (s.kind, s.startIndex, s.endIndex, s.descentM)],
          [for (final s in segments) (s.kind, s.startIndex, s.endIndex, s.descentM)],
          reason: reason,
        );
      }
    });
  }

  test('a working barometer is always believed, however bad the GPS height', () {
    for (var seed = 1; seed <= 12; seed++) {
      final day = seed == 1 ? ordinaryDay() : randomDay(seed);
      final points = record(day, Recorder.everySecond, seed: seed, eleNoiseM: 10);
      final fuser = ElevationFuser();
      points.forEach(fuser.add);
      expect(fuser.badPressure, isEmpty, reason: 'seed $seed');
    }
  });

  test('a GPS height that settles after a tunnel is no reason to doubt the barometer', () {
    final day = DayBuilder()
      ..rest(100)
      ..ski(3000, 5, speed: 5, turn: 5)
      ..rest(100);
    final points = record(day, Recorder.everySecond);
    final fuser = ElevationFuser();
    for (final (i, p) in points.indexed) {
      final wrong = 120 * (1 - (i - 300) / 25).clamp(0.0, 1.0);
      fuser.add(
        TrackPoint(time: p.time, lat: p.lat, lon: p.lon, ele: p.ele! + wrong, pressure: p.pressure),
      );
    }
    expect(fuser.badPressure, isEmpty);
  });
}
