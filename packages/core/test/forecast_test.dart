import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

final t0 = DateTime.utc(2026, 1, 1, 9);

LivePosition friend(
  GeoPoint p,
  ActivityKind kind, {
  String? on,
  double? speed,
  double? pace,
  int? sinceS,
  bool down = false,
}) => LivePosition(
  lat: p.lat,
  lon: p.lon,
  ele: p.ele,
  time: t0,
  speed: speed,
  pace: pace,
  activity: Activity(
    kind: kind,
    featureId: on,
    since: sinceS == null ? null : t0.subtract(Duration(seconds: sinceS)),
    down: down,
  ),
);

LiftRideEstimate rides(int seconds) =>
    LiftRideEstimate(seconds: seconds, fromMapData: false, fromSamples: true, samples: 9);

Piste part(String id, String? name, List<GeoPoint> line, {String? ref}) =>
    Piste(id: id, name: name, ref: ref, difficulty: Difficulty.intermediate, line: line);

double arrivesIn(Forecast f) => f.arrival!.difference(t0).inMilliseconds / 1000;

void main() {
  Forecast after(int seconds, LivePosition p, SkiMap map, {int? ride}) => forecast(
    p,
    map,
    t0.add(Duration(seconds: seconds)),
    liftRide: ride == null ? null : (_) => rides(ride),
  );

  group('on a lift', () {
    // Bends to the east halfway up.
    final chair = lift('chair', [at(0, 0), at(0, 500), at(500, 500)]);
    final next = lift('next', [at(560, 520), at(560, 1500)]);
    final map = mapOf(lifts: [chair, next]);
    final low = friend(at(5, 250), ActivityKind.lift, on: 'chair');

    test('moves along the line to the top and stays there', () {
      final fresh = after(5, low, map, ride: 200);
      expect(fresh.state, ForecastState.live);
      expect(fresh.lift, chair);
      expect(arrivesIn(fresh), closeTo(150, 1));

      final later = after(100, low, map, ride: 200);
      expect(later.state, ForecastState.estimated);
      expect(distanceM(later.point, at(250, 500)), lessThan(3));
      expect(later.fraction, closeTo(0.75, 0.01));
      expect(later.ahead.first, later.point);
      expect(later.ahead.last, chair.top);
      expect(lineLengthM(later.ahead), closeTo(250, 3));
      expect(later.end, chair.top);
      expect(later.endLifts, [next]);

      final due = after(200, low, map, ride: 200);
      expect(due.state, ForecastState.due);
      expect(due.point, chair.top);
      expect(due.fraction, 1);
      expect(arrivesIn(due), closeTo(150, 1));
    });

    test('says nothing any more long after they must have arrived', () {
      final f = after(1200, low, map, ride: 200);
      expect(f.state, ForecastState.unknown);
      expect(f.point, low.geo);
      expect(f.end, isNull);
      expect(f.ahead, isEmpty);
    });

    test('waits a little when the lift stands', () {
      final halted = friend(at(0, 250), ActivityKind.lift, on: 'chair', speed: 0);
      expect(distanceM(after(25, halted, map, ride: 200).point, halted.geo), lessThan(1));
      expect(arrivesIn(after(25, halted, map, ride: 200)), closeTo(180, 1));
    });

    test('learns from this ride when nothing is known about the lift', () {
      final slow = friend(at(0, 500), ActivityKind.lift, on: 'chair', speed: 1.7, sinceS: 300);
      final usual = estimateLiftRide(chair).seconds / 2;
      expect(arrivesIn(after(0, slow, map)), greaterThan(usual * 1.2));
    });

    test('knows who rides down', () {
      final gondola = lift('g', [at(0, 0), at(0, 2000)], twoWay: true);
      final map = mapOf(lifts: [gondola]);
      final down = friend(at(0, 500), ActivityKind.lift, on: 'g', sinceS: 300);
      final f = after(40, down, map, ride: 400);
      expect(f.end, gondola.bottom);
      expect(distanceM(f.point, at(0, 300)), lessThan(15));
      final up = friend(at(0, 500), ActivityKind.lift, on: 'g', sinceS: 110);
      expect(after(40, up, map, ride: 400).end, gondola.top);
      // Newer apps say so themselves, also just after the start.
      final told = friend(at(0, 1800), ActivityKind.lift, on: 'g', sinceS: 30, down: true);
      expect(after(40, told, map, ride: 400).end, gondola.bottom);
    });

    test('is not moved when far from the lift', () {
      final f = after(30, friend(at(300, 100), ActivityKind.lift, on: 'chair'), map);
      expect(f.state, ForecastState.unknown);
    });
  });

  group('on a piste', () {
    // The map cuts run 11 into pieces, one starting beside the end of the one
    // before and one shared with run 12.
    final a = part('a', 'Elf', [at(0, 3000), at(0, 2000)], ref: '11');
    final b = part('b', 'Zwoelf, Elf', [at(20, 1990), at(400, 1500)], ref: '12, 11');
    final c = part('c', 'Elf', [at(400, 1500), at(400, 300)], ref: '11');
    final d = part('d', 'Zwoelf', [at(400, 1500), at(1500, 1000)], ref: '12');
    final valley = lift('valley', [at(430, 290), at(430, 2500)]);
    final map = mapOf(lifts: [valley], pistes: [d, c, b, a]);
    final up = friend(at(10, 2900), ActivityKind.run, on: 'a', speed: 6);

    test('follows the pieces of the named run to its end', () {
      final f = after(10, up, map);
      expect(f.state, ForecastState.live);
      expect(f.piste, a);
      expect(f.end, c.line.last);
      expect(f.endLifts, [valley]);
      expect(f.liftsAhead.single.lift, valley);
      expect(arrivesIn(f), inInclusiveRange(300, 600));

      final later = after(240, up, map);
      expect(later.state, ForecastState.estimated);
      expect(
        [
          for (final p in [a, b, c]) projectOnLine(later.point, p.line)!.distanceM,
        ].reduce(math.min),
        lessThan(1),
        reason: 'on the bent line, not on a straight one',
      );
      expect(later.fraction, inExclusiveRange(f.fraction!, 1));
      expect(later.ahead.first, later.point);
      expect(later.ahead.last, later.end);
    });

    test('never glides beyond the end', () {
      final due = after(900, up, map);
      expect(due.state, ForecastState.due);
      expect(due.point, c.line.last);
      expect(due.fraction, 1);
      expect(after(3600, up, map).state, ForecastState.unknown);
    });

    test('progress goes on from piece to piece', () {
      double done(GeoPoint p, String on) =>
          after(0, friend(p, ActivityKind.run, on: on, speed: 6), map).fraction!;
      expect(done(at(0, 2010), 'a'), closeTo(done(at(25, 1980), 'b'), 0.02));
    });

    test('is where the friend is, not on the longest piste of their run', () {
      final f = after(0, friend(at(400, 1000), ActivityKind.run, on: 'a', speed: 6), map);
      expect(f.piste, c);
    });

    test('depends on the pace and on the speed of the moment', () {
      double time({double? pace, double? speed}) => arrivesIn(
        after(0, friend(at(0, 2900), ActivityKind.run, on: 'a', pace: pace, speed: speed), map),
      );
      expect(time(pace: 1.5), closeTo(time() / 1.5, 2));
      expect(time(speed: 12), lessThan(time() - 10));
      expect(time(speed: 2), greaterThan(time() + 10));
    });

    test('the window grows with the age and the way left', () {
      Duration window(GeoPoint p, int age) {
        final f = after(age, friend(p, ActivityKind.run, on: 'c', speed: 5), map);
        return f.latest!.difference(f.arrival!);
      }

      expect(window(at(400, 1400), 0), greaterThan(window(at(400, 500), 0)));
      // The same place seen a minute ago is less certain than seen just now.
      final old = after(60, friend(at(400, 1400), ActivityKind.run, on: 'c', speed: 5), map);
      final now = after(0, friend(old.point, ActivityKind.run, on: 'c', speed: 5), map);
      expect(
        old.latest!.difference(old.arrival!),
        greaterThan(now.latest!.difference(now.arrival!)),
      );
    });

    test('who stands stays', () {
      final standing = friend(at(12, 2500), ActivityKind.run, on: 'a', speed: 0.1);
      final f = after(60, standing, map);
      expect(f.state, ForecastState.standing);
      expect(f.point, standing.geo);
      expect(f.arrival, isNotNull);
      expect(arrivesIn(after(120, standing, map)), closeTo(arrivesIn(f) + 60, 1));
      expect(after(200, standing, map).state, ForecastState.unknown);

      final rest = after(60, friend(at(0, 2500), ActivityKind.rest), map);
      expect(rest.state, ForecastState.standing);
      expect(rest.arrival, isNull);
    });

    test('off the pistes or without an activity there is only the last point', () {
      for (final p in [
        friend(at(900, 2500), ActivityKind.run, on: 'a', speed: 8),
        friend(at(0, 2500), ActivityKind.unknown, speed: 8),
        LivePosition(lat: 47, lon: 10, time: t0),
      ]) {
        final f = after(60, p, map);
        expect(f.state, ForecastState.unknown);
        expect(f.point, p.geo);
        expect(f.end, isNull);
      }
      expect(after(60, up, SkiMap.empty()).state, ForecastState.unknown);
    });

    test('names the lifts reached by turning off', () {
      final side = lift('side', [at(900, 1250), at(900, 2500)]);
      final link = part('link', null, [at(400, 1500), at(880, 1260)]);
      final map = mapOf(lifts: [valley, side], pistes: [a, b, c, link]);
      final f = after(0, up, map);
      expect(f.end, c.line.last);
      expect([for (final l in f.liftsAhead) l.lift], [side, valley]);
      expect(f.liftsAhead.first.arrival.isBefore(f.liftsAhead.last.arrival), isTrue);
      // Too late to turn off.
      final below = after(0, friend(at(400, 1000), ActivityKind.run, on: 'c', speed: 6), map);
      expect([for (final l in below.liftsAhead) l.lift], [valley]);
    });

    test('keeps a lift beside the run until it is passed', () {
      final red = part('red', 'Rot', [at(0, 2000), at(0, 0)]);
      final middle = lift('middle', [at(40, 1000), at(40, 1900)]);
      final map = mapOf(lifts: [middle], pistes: [red]);
      List<LiftAhead> from(double y) =>
          after(0, friend(at(0, y), ActivityKind.run, on: 'red', speed: 6), map).liftsAhead;
      expect(from(1900).single.arrival.difference(t0).inSeconds, inInclusiveRange(80, 250));
      expect(from(1100).single.arrival.difference(t0).inSeconds, inInclusiveRange(8, 30));
      expect(from(1005).single.arrival.difference(t0).inSeconds, lessThan(3));
      expect(from(800), isEmpty);
    });

    test('goes on to the lift when nothing else is below', () {
      final low = lift('low', [at(0, 10), at(0, 900)]);
      final red = part('red', 'Rot', [at(0, 2000), at(0, 500)]);
      final link = part('link', null, [at(0, 500), at(0, 20)]);
      final top = friend(at(0, 1900), ActivityKind.run, on: 'red', speed: 6);
      final f = after(0, top, mapOf(lifts: [low], pistes: [red, link]));
      expect(f.end, link.line.last);
      expect(f.endLifts, [low]);

      final other = part('blue', 'Blau', [at(10, 500), at(900, 0)]);
      final choice = after(0, top, mapOf(lifts: [low], pistes: [red, link, other]));
      expect(choice.end, red.line.last);
      expect(choice.endLifts, isEmpty);
      expect(choice.liftsAhead.single.lift, low);
    });

    test('names the next lift down the hill, too, as people ski past the first', () {
      List<Lift> next(double y) {
        final far = lift('far', [at(400, y), at(900, 3000)]);
        final on = part('on', 'Tal', [at(400, 300), at(400, y)]);
        final f = after(0, up, mapOf(lifts: [valley, far], pistes: [a, b, c, on]));
        expect(f.end, c.line.last);
        return [for (final l in f.liftsAhead) l.lift];
      }

      expect(next(-700).map((l) => l.id), ['valley', 'far']);
      expect(next(-2200), [valley]);
    });

    test('crosses areas, along the piste drawn through them if there is one', () {
      final area = Piste(
        id: 'area',
        difficulty: Difficulty.easy,
        isArea: true,
        line: [at(-150, 1000), at(150, 1000), at(100, 0), at(-100, 0), at(-150, 1000)],
      );
      final only = mapOf(pistes: [area]);
      final p = friend(at(90, 800), ActivityKind.run, on: 'area', speed: 5);
      final f = after(60, p, only);
      expect(f.state, ForecastState.estimated);
      expect(f.end!.ele, 1500);
      expect(distanceM(f.point, p.geo), inInclusiveRange(150, 500));

      final line = part('line', 'Mitte', [at(50, 1000), at(50, 0)]);
      expect(after(60, p, mapOf(pistes: [area, line])).piste, line);

      final bent = Piste(
        id: 'bent',
        difficulty: Difficulty.easy,
        isArea: true,
        line: [
          at(0, 1000),
          at(900, 1000),
          at(900, 0),
          at(800, 0),
          at(800, 900),
          at(0, 900),
          at(0, 1000), //
        ],
      );
      final around = after(
        60,
        friend(at(50, 950), ActivityKind.run, on: 'bent', speed: 5),
        mapOf(pistes: [bent]),
      );
      expect(around.state, ForecastState.unknown);
    });

    test('survives pistes in a circle and a clock that runs ahead', () {
      final one = part('one', 'Rund', [at(0, 1000), at(500, 1000)]);
      final two = part('two', 'Rund', [at(500, 1000), at(0, 1000)]);
      final p = friend(at(100, 1000), ActivityKind.run, on: 'one', speed: 3);
      final f = after(-30, p, mapOf(pistes: [one, two]));
      expect(f.age, Duration.zero);
      expect(f.state, ForecastState.live);
    });
  });
}
