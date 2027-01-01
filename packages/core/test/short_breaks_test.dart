import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

void main() {
  final start = DateTime.utc(2026, 1, 10, 9);

  /// A day of parts as (kind, minutes), each with lengths and speeds of its own.
  List<Segment> dayOf(List<(SegmentKind, double)> parts) {
    final out = <Segment>[];
    var at = start;
    for (final (i, (kind, minutes)) in parts.indexed) {
      final end = at.add(Duration(seconds: (minutes * 60).round()));
      final run = kind == SegmentKind.run;
      out.add(Segment(
        kind: kind,
        startIndex: i * 10,
        endIndex: i * 10 + 10,
        start: at,
        end: end,
        distanceM: kind == SegmentKind.rest ? 7 : 1000.0 * (i + 1),
        ascentM: kind == SegmentKind.lift ? 300 : 0,
        descentM: run ? 200 : 0,
        maxSpeed: run ? 10.0 + i : 5,
        avgSpeed: run ? 1000.0 * (i + 1) / (minutes * 60) : 4,
        avgSlopeDeg: run ? 10 : null,
        maxSlopeDeg: run ? 20.0 + i : null,
        featureId: run ? 'p$i' : null,
        featureIds: [if (run) 'p$i'],
        pistes: [
          if (run)
            const PisteRide(pisteId: 'p', difficulty: Difficulty.easy, distanceM: 500, maxSpeed: 9),
        ],
      ));
      at = end;
    }
    return out;
  }

  const run = SegmentKind.run, lift = SegmentKind.lift, rest = SegmentKind.rest;
  String brief(List<Segment> day) =>
      [for (final s in day) '${s.kind.name} ${s.duration.inMinutes}'].join(', ');
  String joined(List<(SegmentKind, double)> parts) => brief(joinShortBreaks(dayOf(parts)));

  test('a short break belongs to the run before it, and a run is one again', () {
    expect(joined([(lift, 6), (run, 4), (rest, 2), (run, 3), (rest, 3), (lift, 6)]),
        'lift 6, run 12, lift 6');
  });

  test('after a lift it belongs to the run that follows, between lifts to the second', () {
    expect(joined([(lift, 6), (rest, 2), (run, 4)]), 'lift 6, run 6');
    expect(joined([(lift, 6), (rest, 2), (lift, 4)]), 'lift 6, lift 6');
    expect(joined([(rest, 2), (lift, 4)]), 'lift 6');
  });

  test('a long break stays, and so does one of which nobody knows what follows', () {
    expect(joined([(run, 4), (rest, 40), (run, 3)]), 'run 4, rest 40, run 3');
    expect(joined([(lift, 6), (rest, 2)]), 'lift 6, rest 2');
    expect(joined([(run, 6), (rest, 2)]), 'run 8');
    expect(joined([(lift, 6), (rest, 5), (rest, 30), (lift, 6)]), 'lift 6, rest 5, rest 30, lift 6');
    expect(joined(const []), '');
  });

  test('only the times grow, and nothing of the day is lost', () {
    final day = dayOf([(run, 4), (rest, 2), (run, 3), (rest, 1), (lift, 6)]);
    final all = joinShortBreaks(day);
    final whole = all.first;
    expect((whole.startIndex, whole.endIndex, all.last.startIndex), (0, 40, 40));
    expect((whole.start, all.last.end), (day.first.start, day.last.end));
    expect((whole.distanceM, whole.descentM, whole.ascentM), (4000, 400, 0));
    expect((whole.maxSpeed, whole.maxSlopeDeg, whole.avgSlopeDeg), (12, 22, 10));
    // 4 km in the 7 minutes of movement, not in the 10 it took.
    expect(whole.avgSpeed, closeTo(4000 / 420, 0.001));
    expect(whole.featureId, 'p2');
    expect(whole.featureIds, ['p0', 'p2']);
    expect((whole.pistes.single.distanceM, whole.pistes.single.maxSpeed), (1000, 9));
  });

  test('the totals tell both ways', () {
    final stats = computeStats(const [], dayOf([(run, 4), (rest, 2), (run, 3), (lift, 6), (rest, 9)]));
    final joined = stats.withoutShortBreaks;
    (int, int, int, int) times(TrackStats s) =>
        (s.runCount, s.skiTime.inMinutes, s.liftTime.inMinutes, s.restTime.inMinutes);
    expect(times(stats), (2, 7, 6, 11));
    expect(times(joined), (1, 9, 6, 9));
    expect(joined.totalTime, stats.totalTime);
    expect((joined.avgSkiSpeed, joined.skiDistanceM), (stats.avgSkiSpeed, stats.skiDistanceM));
  });
}
