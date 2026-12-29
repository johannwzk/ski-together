import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

/// Two valleys side by side. Lift "west" starts at the bottom of the west side,
/// lift "east" 1000 m further east. A piste leads down along each, and the easy
/// "traverse" from the top of west over to the east side.
final _west = lift('west', [at(0, 0), at(0, 1200)]);
final _east = lift('east', [at(1000, 0), at(1000, 1200)]);
final _westRun = piste('west-run', [at(20, 1190), at(150, 600), at(20, 10)]);
final _eastRun = piste('east-run', [at(1020, 1190), at(1100, 600), at(1020, 10)]);
final _traverse = piste('traverse', [at(20, 1200), at(600, 900), at(1090, 640)]);

SkiMap _map({List<Piste> more = const [], List<Lift> lifts = const []}) =>
    mapOf(lifts: [_west, _east, ...lifts], pistes: [_westRun, _eastRun, _traverse, ...more]);

List<String?> _names(SkiRoute? route) =>
    [for (final leg in route!.legs) leg.lift?.name ?? leg.piste?.name];

const _anyone = SkierProfile();

void main() {
  final router = SkiRouter(_map(), rideSeconds: (_) => 300);

  test('rides and skis from one side to the other', () {
    final route = router.route(at(0, 0), at(1000, 0), _anyone);
    expect(_names(route), ['west', 'traverse', 'east-run']);
    final ride = route!.legs.first;
    expect(ride.seconds, inInclusiveRange(301, 450), reason: 'ride and a queue');
    expect(route.legs[1].seconds, inInclusiveRange(150, 400));
    expect(route.seconds, closeTo(route.legs.fold<double>(0, (s, l) => s + l.seconds), 1e-9));
  });

  test('legs follow each other on the map', () {
    final route = router.route(at(0, 0), at(1000, 0), _anyone)!;
    for (var i = 1; i < route.legs.length; i++) {
      expect(distanceM(route.legs[i - 1].line.last, route.legs[i].line.first), lessThan(130));
    }
    expect(distanceM(route.legs.first.line.first, at(0, 0)), lessThan(1));
    expect(distanceM(route.legs.last.line.last, at(1000, 0)), lessThan(130));
  });

  test('never goes back up a piste', () {
    // From the middle of the east run the top is only reached by lift.
    final route = router.route(at(1100, 600), at(1020, 1190), _anyone);
    expect(_names(route), ['east-run', 'east']);
    expect(router.route(at(1100, 600), at(0, 0), _anyone), isNull,
        reason: 'nothing leads back to the west side');
  });

  test('skis straight down when the goal is below on the same piste', () {
    final route = router.route(at(1090, 700), at(1080, 300), _anyone)!;
    expect(_names(route), ['east-run']);
    expect(route.seconds, inInclusiveRange(50, 120));
  });

  test('faster skiers arrive sooner, but ride no faster', () {
    final slow = router.route(at(0, 0), at(1000, 0), _anyone)!;
    final fast = router.route(at(0, 0), at(1000, 0), const SkierProfile(speedFactor: 2))!;
    expect(fast.legs.first.seconds, closeTo(slow.legs.first.seconds, 1));
    expect(fast.legs[1].seconds, lessThan(slow.legs[1].seconds * 0.7));
  });

  test('keeps to the difficulty, or finds nothing', () {
    final hard = SkiRouter(mapOf(lifts: [
      _west,
      _east,
    ], pistes: [
      _eastRun,
      piste('traverse', _traverse.line, difficulty: Difficulty.advanced),
    ]));
    const careful = SkierProfile(maxDifficulty: Difficulty.easy);
    expect(hard.route(at(0, 0), at(1000, 0), careful), isNull);
    expect(hard.route(at(0, 0), at(1000, 0), _anyone), isNotNull);
  });

  test('unmarked difficulty is judged by steepness', () {
    // 0.25 m per metre is 14 degrees: a red piste.
    final map = mapOf(
        lifts: [_east], pistes: [piste('run', _eastRun.line, difficulty: Difficulty.unknown)]);
    final from = at(1000, 1200), to = at(1000, 0);
    expect(SkiRouter(map).route(from, to, const SkierProfile(maxDifficulty: Difficulty.easy)),
        isNull);
    expect(
        SkiRouter(map).route(from, to, const SkierProfile(maxDifficulty: Difficulty.intermediate)),
        isNotNull);
  });

  test('someone on a lift first rides to the top', () {
    final route = router.route(at(5, 900), at(1000, 0), _anyone, onLiftId: 'west')!;
    expect(_names(route), ['west', 'traverse', 'east-run']);
    expect(route.legs.first.seconds, closeTo(75, 3), reason: 'a quarter of the ride is left');
  });

  test('starts off the piste, with the wrong height from the phone', () {
    final route = router.route(at(300, 1160, 1735), at(1000, 0), _anyone);
    expect(_names(route), containsAllInOrder(['traverse', 'east-run']));
  });

  test('is null far away from everything and on an empty map', () {
    expect(router.route(at(9000, 9000), at(0, 0), _anyone), isNull);
    expect(router.route(at(0, 0), at(9000, 9000), _anyone), isNull);
    expect(SkiRouter(SkiMap.empty()).route(at(0, 0), at(500, 0), _anyone), isNull);
  });

  test('walks over to a lift close by', () {
    final near = lift('near', [at(-150, 0), at(-150, 1000)]);
    final route = SkiRouter(_map(lifts: [near])).route(at(0, 0), at(-150, 1000), _anyone)!;
    expect(route.legs.first.lift, isNull);
    expect(route.legs.last.lift?.id, 'near');
  });

  test('crosses pistes drawn as areas, only downhill', () {
    final area = piste('field', [
      at(900, 1250), at(1150, 1250), at(1150, 500), at(900, 500), at(900, 1250), //
    ], isArea: true);
    final lower = piste('lower', [at(1000, 520), at(1050, 200), at(1010, 10)]);
    final router = SkiRouter(mapOf(lifts: [_east], pistes: [area, lower]));
    expect(_names(router.route(at(1000, 1200), at(1000, 0), _anyone)), ['field', 'lower']);
    expect(_names(router.route(at(950, 900), at(1100, 600), _anyone)), ['field']);
    expect(_names(router.route(at(950, 900), at(1000, 1200), _anyone)), ['field', 'lower', 'east']);
  });

  test('an unnamed area takes the name of the piste through it', () {
    final area = Piste(
        id: 'a1',
        difficulty: Difficulty.easy,
        isArea: true,
        line: [at(1000, 1250), at(1160, 1250), at(1160, 300), at(1000, 300), at(1000, 1250)]);
    final router = SkiRouter(mapOf(lifts: [_east], pistes: [area, _eastRun]));
    expect(_names(router.route(at(1000, 1200), at(1000, 0), _anyone)), ['east-run']);
  });

  test('reachFrom agrees with route', () {
    final reach = router.reachFrom(at(0, 0), _anyone);
    expect(reach.secondsTo(at(1000, 0)),
        closeTo(router.route(at(0, 0), at(1000, 0), _anyone)!.seconds, 1e-6));
    expect(reach.secondsTo(at(9000, 0)), isNull);
  });
}
