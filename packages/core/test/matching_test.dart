import 'package:ski_core/ski_core.dart';
import 'package:ski_core/src/stats.dart' show measureSegment;
import 'package:test/test.dart';

import 'synthetic_map.dart';

void main() {
  group('lifts', () {
    final left = lift('left', [at(0, 0), at(0, 1500)]);
    final right = lift('right', [at(45, 0), at(45, 1500)]);
    final short = lift('short', [at(0, 0), at(0, 600)]);
    final slope = piste('slope', [at(20, 1500), at(20, 0)]);
    final map = mapOf(lifts: [left, right, short], pistes: [slope]);

    test('noisy points choose between parallel lifts', () {
      for (var seed = 0; seed < 20; seed++) {
        expect(matchLift(trackAlong(left.line, noiseM: 25, seed: seed), map), left);
        expect(matchLift(trackAlong(right.line, noiseM: 25, seed: seed), map), right);
      }
    });

    test('two fixes at the ends are enough', () {
      final ride = trackAlong(right.line);
      expect(matchLift([ride.first, ride.last], map), right);
    });

    test('the length separates lifts on the same line', () {
      expect(matchLift(trackAlong(short.line, noiseM: 10), map), short);
      expect(matchLift(trackAlong(left.line, noiseM: 10), map), left);
    });

    test('waiting in the queue does not matter', () {
      final ride = trackAlong(right.line, noiseM: 10);
      final queue = [
        for (var i = 0; i < 300; i++)
          TrackPoint(time: ride.first.time, lat: at(0, -30).lat, lon: at(0, -30).lon),
      ];
      expect(matchLift([...queue, ...ride], map), right);
    });

    test('down is a ride too, but not on a drag lift, unless the map says so', () {
      Lift? down(LiftType type, {bool twoWay = false}) => matchLift(
          trackAlong(slope.line, noiseM: 10),
          mapOf(lifts: [lift('l', left.line, type: type, twoWay: twoWay)]));
      expect(down(LiftType.gondola)?.id, 'l');
      expect(down(LiftType.chairLift)?.id, 'l');
      expect(down(LiftType.platter), isNull);
      expect(down(LiftType.platter, twoWay: true)?.id, 'l');
    });

    test('a chairlift that begins next to a magic carpet is not the carpet', () {
      final carpet = lift('carpet', [at(10, 0), at(10, 200)], type: LiftType.magicCarpet);
      final map = mapOf(lifts: [left, carpet]);
      final ride = trackAlong(left.line, speed: 3.5);
      expect(matchLift(ride.sublist(0, 40), map), left);
      expect(matchLift(trackAlong(carpet.line, speed: 1), map), carpet);
    });

    test('crossing below a lift or being elsewhere gives nothing', () {
      expect(matchLift(trackAlong([at(-300, 700), at(300, 750)]), map), isNull);
      expect(matchLift(trackAlong([at(300, 0), at(300, 1500)]), map), isNull);
      expect(matchLift(const [], map), isNull);
    });

    test('nearestLift respects the limit', () {
      expect(nearestLift(at(35, 800), map), right);
      expect(nearestLift(at(120, 800), map), isNull);
    });
  });

  group('pistes', () {
    final upper = piste('upper', [at(0, 2000), at(0, 1000)]);
    final lower = piste('lower', [at(0, 1000), at(0, 0)]);
    final parallel = piste('parallel', [at(50, 2000), at(50, 0)]);
    final crossing = piste('crossing', [at(-500, 520), at(500, 480)]);
    final map = mapOf(pistes: [upper, lower, parallel, crossing]);
    List<String> names(List<TrackPoint> run) => [for (final p in matchPistes(run, map)) p.id];

    test('come in order, without the ones only crossed', () {
      expect(names(trackAlong([at(5, 2000), at(5, 0)], noiseM: 8)), ['upper', 'lower']);
    });

    test('do not flicker between parallel ones', () {
      for (var seed = 0; seed < 20; seed++) {
        // A line drifting towards the middle, but closer to the right piste.
        final run = trackAlong([at(50, 2000), at(30, 1000), at(50, 0)], noiseM: 20, seed: seed);
        expect(names(run), ['parallel']);
      }
    });

    test('wide turns stay on the piste', () {
      final turns = [for (var i = 0; i <= 50; i++) at(i.isEven ? -14 : 14, 2000 - i * 40)];
      expect(names(trackAlong(turns)), ['upper', 'lower']);
    });

    test('powder has no name', () {
      expect(names(trackAlong([at(400, 2000), at(420, 700)])), isEmpty);
      expect(names(trackAlong([at(0, 2000), at(0, 1500), at(200, 1300), at(200, 0)])), ['upper']);
    });

    test('sparse fixes work', () {
      expect(names(trackAlong([at(0, 2000), at(0, 0)], stepM: 150)), ['upper', 'lower']);
    });

    test('an area counts when skied through, a line inside it wins', () {
      final field = piste('field', [at(-200, 0), at(200, 0), at(200, 900), at(-200, 900), at(-200, 0)],
          isArea: true);
      final open = mapOf(pistes: [field, lower]);
      expect(matchPistes(trackAlong([at(150, 880), at(150, 20)]), open), [field]);
      expect(matchPistes(trackAlong([at(3, 880), at(3, 20)]), open), [lower]);
    });

    test('cut a run into parts', () {
      List<String?> parts(List<TrackPoint> run) {
        final whole = Segment(
          kind: SegmentKind.run,
          startIndex: 0,
          endIndex: run.length - 1,
          start: run.first.time,
          end: run.last.time,
          distanceM: 0,
          ascentM: 0,
          descentM: 0,
        );
        final result = runParts(run, whole, map);
        // Nothing is lost or counted twice.
        expect(result.first.startIndex, 0);
        expect(result.last.endIndex, run.length - 1);
        for (var i = 1; i < result.length; i++) {
          expect(result[i].startIndex, result[i - 1].endIndex);
        }
        return [for (final p in result) p.featureId];
      }

      expect(parts(trackAlong([at(5, 2000), at(5, 0)], noiseM: 8)), ['upper', 'lower']);
      expect(parts(trackAlong([at(400, 2000), at(420, 700)])), [null]);
      expect(parts(trackAlong([at(0, 2000), at(0, 1500), at(200, 1300), at(200, 0)])), [
        'upper',
        null,
      ]);
      // A short way off the piste belongs to it.
      expect(
        parts(trackAlong([at(0, 2000), at(0, 1500), at(-60, 1450), at(0, 1400), at(0, 1100)])),
        ['upper'],
      );
      final run = trackAlong([at(0, 2000), at(0, 0)]);
      final [upper, lower] = runParts(
        run,
        Segment(
          kind: SegmentKind.run,
          startIndex: 0,
          endIndex: run.length - 1,
          start: run.first.time,
          end: run.last.time,
          distanceM: 0,
          ascentM: 0,
          descentM: 0,
        ),
        map,
      );
      expect(upper.descentM, closeTo(250, 15));
      expect(lower.descentM, closeTo(250, 15));
      expect(upper.avgSlopeDeg, closeTo(14, 1));
    });

    test('a stretch shared by two pistes belongs to the one skied', () {
      Piste numbered(String id, String ref, double from, double to) => Piste(
        id: id,
        ref: ref,
        difficulty: Difficulty.easy,
        line: [at(0, from), at(0, to)],
      );
      final map = mapOf(pistes: [
        numbered('a', '30', 2400, 1800),
        numbered('b', '30, 32', 1800, 1200),
        numbered('c', '30', 1200, 600),
        numbered('d', '40', 600, 570),
        numbered('e', '32', 570, 0),
      ]);
      final run = trackAlong([at(0, 2400), at(0, 0)]);
      final whole = measureSegment(run, SegmentKind.run, 0, run.length - 1);
      final parts = runParts(run, whole, map);
      expect([for (final p in parts) map.pisteById[p.featureId]?.ref], ['30', '32']);
      final rides = pisteRides(run, whole, map);
      expect([for (final r in rides) r.ref], ['30', '32']);
      expect(rides.first.distanceM, closeTo(1830, 60));
      expect(rides.first.maxSpeed, parts.first.maxSpeed);
    });

    test('nearestPiste uses the heading', () {
      expect(nearestPiste(at(20, 1500), map), upper);
      expect(nearestPiste(at(8, 505), map, headingDeg: 180), lower);
      expect(nearestPiste(at(300, 1500), map), isNull);
    });
  });

  test('the area is the one most points are in', () {
    final map = mapOf(pistes: [piste('p', [at(0, 1000), at(0, 0)])]);
    expect(areaOf(trackAlong([at(0, 1000), at(0, 0)]), map), testArea);
    expect(areaOf(trackAlong([at(5000, 1000), at(5000, 0)]), map), isNull);
  });
}
