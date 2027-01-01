import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

void main() {
  final red = piste('red', [at(0, 2000), at(200, 1000), at(0, 0)],
      difficulty: Difficulty.intermediate);
  final map = mapOf(pistes: [red]);

  Segment run(List<TrackPoint> points) => Segment(
        kind: SegmentKind.run,
        startIndex: 0,
        endIndex: points.length - 1,
        start: points.first.time,
        end: points.last.time,
        distanceM: 0,
        ascentM: 0,
        descentM: 0,
      );

  List<RunPace> measure(List<GeoPoint> line, double speed) {
    final points = trackAlong(line, speed: speed, noiseM: 5);
    return measureRuns([run(points)], points, map);
  }

  group('measureRuns', () {
    test('compares with a relaxed skier on the same piste', () {
      for (final speed in [4.0, 11.0]) {
        final (:seconds, :relaxedSeconds) = measure(red.line, speed).single;
        expect(seconds, closeTo(lineLengthM(red.line) / speed, 30));
        expect(relaxedSeconds / seconds, closeTo(speed / 5.5, 0.15));
      }
    });

    test('leaves out runs off the pistes and short ones', () {
      expect(measure([at(900, 2000), at(900, 0)], 8), isEmpty);
      expect(measure([at(0, 200), at(0, 0)], 8), isEmpty);
    });
  });

  group('learnPace', () {
    RunPace at(double pace, {double minutes = 5}) =>
        (seconds: minutes * 60 / pace, relaxedSeconds: minutes * 60);

    test('is 1 with little to learn from', () {
      expect(learnPace(const []), 1);
      expect(learnPace([at(2), at(2)]), 1);
      expect(learnPace([at(1.8, minutes: 1), at(1.8, minutes: 1), at(1.8, minutes: 1)]),
          inInclusiveRange(1.01, 1.15));
    });

    test('comes close to the real pace after a day', () {
      expect(learnPace(List.filled(15, at(1.5))), closeTo(1.4, 0.05));
      expect(learnPace(List.filled(15, at(0.7))), closeTo(0.75, 0.05));
    });

    test('is not thrown off by a lunch or a race', () {
      final usual = List.filled(10, at(1.2));
      expect(learnPace([...usual, at(0.05), at(0.1), at(6)]), closeTo(learnPace(usual), 0.05));
    });

    test('stays within limits and ignores nonsense', () {
      expect(learnPace(List.filled(500, at(9))), maxPace);
      expect(learnPace(List.filled(500, at(0.01))), minPace);
      expect(learnPace(List.filled(9, (seconds: 0, relaxedSeconds: 0))), 1);
    });
  });

  test('a position carries the pace, within limits', () {
    LivePosition sent(double? pace) => LivePosition.fromJson(
        LivePosition(lat: 1, lon: 2, time: DateTime.utc(2026), pace: pace).toJson());
    expect(sent(1.3).pace, 1.3);
    expect(sent(null).pace, isNull);
    expect(sent(0).pace, minPace);
    expect(sent(1e9).pace, maxPace);
  });

  test('a position says when the battery saver stops the GPS, and only then', () {
    Map<String, dynamic> sent(bool on) =>
        LivePosition(lat: 1, lon: 2, time: DateTime.utc(2026), batterySaver: on).toJson();
    expect(LivePosition.fromJson(sent(true)).batterySaver, isTrue);
    expect(LivePosition.fromJson(sent(false)).batterySaver, isFalse);
    expect(sent(false), isNot(contains('batterySaver')));
  });
}
