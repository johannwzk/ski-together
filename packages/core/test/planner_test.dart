import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

/// Lift "west" and lift "east", 1000 m apart, each with a run. "traverse" leads
/// from the top of west to the middle of the east run, and "shortcut" turns off
/// the west run halfway and ends at the bottom of east. "link" is a short piece
/// without a name at the foot of west. "lost" ends in the woods.
final _west = lift('west', [at(0, 0), at(0, 1200)]);
final _east = lift('east', [at(1000, 0), at(1000, 1200)]);
final _map = mapOf(lifts: [
  _west,
  _east,
], pistes: [
  piste('west-run', [at(20, 1190), at(150, 600), at(20, 10)]),
  piste('east-run', [at(1020, 1190), at(1100, 600), at(1020, 10)]),
  piste('traverse', [at(20, 1200), at(600, 900), at(1090, 640)]),
  piste('shortcut', [at(150, 600), at(600, 300), at(990, 10)], difficulty: Difficulty.advanced),
  piste('lost', [at(10, 1210), at(-800, 900), at(-1500, 500)]),
]);

String _name(RouteStep s) => s.label;
List<String> _names(RoutePlan plan) => plan.steps.map(_name).toList();
Set<String> _options(RoutePlanner planner, RoutePlan plan) =>
    planner.options(plan).map((o) => o.featureId).toSet();

void main() {
  final router = SkiRouter(_map, rideSeconds: (_) => 300);
  final planner = RoutePlanner(router, const SkierProfile());
  RoutePlan planOf(List<String> ids, {GeoPoint? from}) =>
      ids.fold(planner.begin(planner.startNear(from ?? at(0, 0))!), (p, id) => planner.add(p, id)!);

  group('start', () {
    test('snaps to a station rather than to the piste next to it', () {
      final start = planner.startNear(at(30, 40))!;
      expect(start.lift?.id, 'west');
      expect(start.atTop, isFalse);
      expect(planner.startNear(at(-20, 1190))!.atTop, isTrue);
    });

    test('snaps to a piste, and to nothing far away', () {
      final start = planner.startNear(at(170, 650))!;
      expect(start.piste?.id, 'west-run');
      expect(distanceM(start.place, at(140, 650)), lessThan(15));
      expect(planner.startNear(at(-1000, 100)), isNull);
    });

    test('may be any place', () {
      final plan = planner.begin(RouteStart(at(60, 60)));
      expect(_options(planner, plan), contains('west'));
      expect(planner.add(plan, 'west')!.steps.single.way, isNotEmpty);
    });
  });

  group('options', () {
    test('are what starts where one stands', () {
      expect(_options(planner, planOf([])), {'west'});
      expect(_options(planner, planOf(['west'])), {'west-run', 'traverse', 'lost'});
    });

    test('include what turns off on the way down', () {
      expect(_options(planner, planOf(['west', 'west-run'])), {'west', 'shortcut'});
    });

    test('say when nothing leads on', () {
      final top = planOf(['west']);
      expect({for (final o in planner.options(top)) o.featureId: o.leadsOn},
          {'west-run': true, 'traverse': true, 'lost': false});
      final lost = planner.add(top, 'lost')!;
      expect(lost.steps.last.leadsOn, isFalse);
      expect(planner.options(lost), isEmpty);
    });
  });

  test('a piste is skied to its end, or left where the next one turns off', () {
    final whole = planOf(['west', 'west-run']);
    expect(distanceM(whole.steps.last.end, at(20, 10)), lessThan(5));
    final shorter = planner.add(whole, 'shortcut')!;
    expect(_names(shorter), ['west', 'west-run', 'shortcut']);
    expect(distanceM(shorter.steps[1].end, at(150, 600)), lessThan(40));
    expect(shorter.undo, same(whole));
    expect(distanceM(shorter.undo!.steps.last.end, at(20, 10)), lessThan(5));
  });

  test('laps are one tap each', () {
    final plan = planOf(['west', 'west-run', 'west', 'west-run', 'west', 'west-run']);
    expect(plan.liftCount, 3);
    expect(plan.runCount, 3);
    expect(plan.steps.expand((s) => s.filledIn), isEmpty);
    final once = planOf(['west', 'west-run']).secondsAt(1);
    expect(plan.secondsAt(1), closeTo(3 * once, 60));
    expect(plan.secondsAt(2), lessThan(plan.secondsAt(1)));
  });

  test('riding the same lift again fills in the run', () {
    final plan = planOf(['west', 'west']);
    expect(_names(plan), ['west', 'west']);
    expect(plan.steps.last.filledIn.single.piste?.id, 'west-run');
    expect(plan.runCount, 1);
  });

  test('fills the gap to something far away within the limit, undone in one step', () {
    const careful = SkierProfile(maxDifficulty: Difficulty.easy);
    final plan = RoutePlanner(router, careful);
    final filled = plan.add(plan.begin(planner.startNear(at(0, 0))!), 'east')!;
    final ids = [for (final part in filled.steps.single.filledIn) (part.lift?.id ?? part.piste?.id)];
    expect(ids, ['west', 'traverse', 'east-run']);
    expect(filled.aboveLimitM(careful.maxDifficulty), isEmpty);
    expect(filled.liftCount, 2);
    expect(filled.undo!.steps, isEmpty);

    final hard = plan.add(plan.add(plan.begin(planner.startNear(at(0, 0))!), 'west')!, 'shortcut')!;
    expect(hard.aboveLimitM(careful.maxDifficulty).keys, [Difficulty.advanced]);
  });

  test('says that a ski route is not groomed only when the map does', () {
    for (final (grooming, ungroomed) in [('backcountry', true), (null, false)]) {
      final route = piste('route', [at(0, 1200), at(300, 1000), at(990, 20)],
          difficulty: Difficulty.freeride, grooming: grooming);
      final router = SkiRouter(mapOf(lifts: _map.lifts, pistes: [..._map.pistes, route]));
      final planner = RoutePlanner(router, const SkierProfile());
      final plan = planner.add(
          planner.add(planner.begin(planner.startNear(at(0, 0))!), 'west')!, 'route')!;
      expect(plan.aboveLimitM(Difficulty.expert).keys, [Difficulty.freeride]);
      expect(plan.skiRoutesUngroomed, ungroomed);
    }
  });

  test('includes the part of a piste that was tapped', () {
    final traversed = planOf(['west', 'traverse']);
    final lower = planner.add(traversed, 'east-run', near: at(1080, 300))!;
    expect(distanceM(lower.steps.last.ride.first.line.first, at(1090, 640)), lessThan(60));
    // The upper part takes a ride on the lift first.
    final upper = planner.add(traversed, 'east-run', near: at(1030, 1100))!;
    expect(upper.steps.last.filledIn.map((p) => p.lift?.id), contains('east'));
  });

  test('null for what is not on the map or out of reach', () {
    expect(planner.add(planOf([]), 'nothing'), isNull);
    final far = mapOf(lifts: [_west, lift('far', [at(9000, 0), at(9000, 900)])], pistes: _map.pistes);
    final other = RoutePlanner(SkiRouter(far), const SkierProfile());
    expect(other.add(other.begin(other.startNear(at(0, 0))!), 'far'), isNull);
  });

  test('comes back the same from its stops', () {
    final plan = planOf(['west', 'west-run', 'shortcut', 'east', 'east-run', 'east']);
    final stops = [
      for (final s in plan.toStops(startLabel: 'Bottom of west')) RouteStop.fromJson(s.toJson()),
    ];
    expect(stops, hasLength(7));
    final again = planner.fromStops(stops)!;
    expect(_names(again), _names(plan));
    expect(again.start.lift?.id, 'west');
    expect(again.secondsAt(1), closeTo(plan.secondsAt(1), 5));
    for (final (i, step) in again.steps.indexed) {
      expect(distanceM(step.end, plan.steps[i].end), lessThan(5));
    }
  });

  test('survives a changed map', () {
    final stops = planOf(['west', 'traverse', 'east-run', 'east']).toStops();
    final renamed = mapOf(lifts: [
      _west,
      Lift(id: 'new-id', type: LiftType.gondola, line: _east.line, name: 'east', areaIds: const ['area']),
    ], pistes: [
      for (final p in _map.pistes)
        if (p.id != 'traverse') p,
    ]);
    final other = RoutePlanner(SkiRouter(renamed), const SkierProfile());
    final plan = other.fromStops(stops)!;
    expect(plan.steps.last.lift?.id, 'new-id');
    expect(other.fromStops(const []), isNull);
  });

  group('on the real map of See', () {
    final map = decodeSkiMap(
        jsonDecode(File('test/fixtures/see.json').readAsStringSync()) as Map<String, Object?>);
    final planner = RoutePlanner(SkiRouter(map), const SkierProfile());

    test('every lift offers something that can be taken', () {
      for (final lift in map.lifts) {
        final top = planner.add(planner.begin(planner.startNear(lift.bottom)!), lift.id)!;
        final options = planner.options(top);
        expect(options, isNotEmpty, reason: lift.name);
        for (final option in options) {
          final plan = planner.add(top, option.featureId);
          expect(plan?.steps, hasLength(2), reason: '${lift.name}, ${option.featureId}');
          expect(plan!.steps.last.filledIn, isEmpty, reason: '${lift.name}, ${option.featureId}');
        }
      }
    });

    test('a day out and back comes back from its stops', () {
      var plan = planner.begin(planner.startNear(map.lifts.first.bottom)!);
      for (final lift in map.lifts.take(8)) {
        plan = planner.add(plan, lift.id)!;
      }
      final again = planner.fromStops(plan.toStops())!;
      expect(again.steps.map((s) => s.featureId), plan.steps.map((s) => s.featureId));
      expect(again.secondsAt(1), closeTo(plan.secondsAt(1), 60));
    });
  });
}
