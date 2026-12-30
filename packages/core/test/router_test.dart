import 'package:ski_core/ski_core.dart';
import 'package:ski_core/src/spatial.dart';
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
    expect(ride.seconds, closeTo(300 + liftWaitSeconds(_west), 30), reason: 'ride and wait');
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

  group('with a limit', () {
    const careful = SkierProfile(maxDifficulty: Difficulty.easy);
    final hardTraverse = piste('hard', _traverse.line, difficulty: Difficulty.advanced);

    test('goes beyond it when there is no other way, and says so', () {
      final router = SkiRouter(mapOf(lifts: [_west, _east], pistes: [_eastRun, hardTraverse]));
      final route = router.route(at(0, 0), at(1000, 0), careful)!;
      expect(_names(route), ['west', 'hard', 'east-run']);
      expect(route.aboveLimitM.keys, [Difficulty.advanced]);
      expect(route.aboveLimitM.values.single, closeTo(lineLengthM(_traverse.line), 60));
      expect(router.route(at(0, 0), at(1000, 0), _anyone)!.aboveLimitM, isEmpty);
    });

    test('keeps to it if there is any way, even a long one', () {
      final detour = piste('detour', [
        at(20, 1200), at(-900, 1100), at(-900, 1000), at(600, 850), at(1085, 630), //
      ]);
      final router =
          SkiRouter(mapOf(lifts: [_west, _east], pistes: [_eastRun, hardTraverse, detour]));
      final route = router.route(at(0, 0), at(1000, 0), careful)!;
      expect(_names(route), contains('detour'));
      expect(route.aboveLimitM, isEmpty);
      expect(_names(router.route(at(0, 0), at(1000, 0), _anyone)), contains('hard'));
    });

    test('takes the shortest hard stretch', () {
      final link = piste('link', [at(145, 620), at(600, 610), at(1090, 600)],
          difficulty: Difficulty.advanced);
      final router =
          SkiRouter(mapOf(lifts: [_west, _east], pistes: [_westRun, _eastRun, hardTraverse, link]));
      final route = router.route(at(0, 1200), at(1000, 0), careful)!;
      expect(_names(route), ['west-run', 'link', 'east-run']);
    });

    test('leads away from the middle of a piste that is too hard', () {
      final router = SkiRouter(mapOf(lifts: [_west, _east], pistes: [_eastRun, hardTraverse]));
      final route = router.route(at(600, 900), at(1000, 0), careful)!;
      expect(_names(route), ['hard', 'east-run']);
      expect(route.aboveLimitM[Difficulty.advanced], closeTo(555, 60));
      expect(router.route(at(300, 1050), at(600, 900), careful)!.aboveLimitM, isNotEmpty,
          reason: 'also to a place on the same piste');
    });

    test('an ungroomed piste is a ski route, whatever its colour', () {
      for (final grooming in ['backcountry', 'mogul']) {
        final rough = piste('rough', _traverse.line, grooming: grooming);
        SkiRoute route(GeoPoint from, GeoPoint to, [List<Piste> more = const []]) =>
            SkiRouter(mapOf(lifts: [_west, _east], pistes: [_eastRun, rough, ...more]))
                .route(from, to, _anyone)!;

        final only = route(at(0, 0), at(1000, 0));
        expect(_names(only), ['west', 'rough', 'east-run']);
        expect(only.aboveLimitM.keys, [Difficulty.freeride]);
        expect(only.skiRoutesUngroomed, isTrue);
        expect(route(at(600, 900), at(1000, 0)).aboveLimitM.keys, [Difficulty.freeride],
            reason: 'away from the middle of it');
        expect(route(at(0, 0), at(600, 900)).aboveLimitM.keys, [Difficulty.freeride],
            reason: 'to somebody who waits there');

        final other = piste('other', [at(20, 1200), at(500, 1000), at(1095, 650)]);
        final groomed = route(at(0, 0), at(1000, 0), [other]);
        expect(_names(groomed), ['west', 'other', 'east-run']);
        expect(groomed.aboveLimitM, isEmpty);
      }
    });

    test('of a ski route without a word on grooming, nobody claims that it has none', () {
      final silent = piste('silent', _traverse.line, difficulty: Difficulty.freeride);
      final map = mapOf(lifts: [_west, _east], pistes: [_eastRun, silent]);
      final way = SkiRouter(map).route(at(0, 0), at(1000, 0), _anyone)!;
      expect(way.aboveLimitM.keys, [Difficulty.freeride]);
      expect(way.skiRoutesUngroomed, isFalse);
    });

    test('and so is one that is called a ski route', () {
      Difficulty of(String? name, {String? ref, Difficulty difficulty = Difficulty.easy}) => Piste(
            id: 'p',
            name: name,
            ref: ref,
            difficulty: difficulty,
            grooming: 'classic',
            line: const [],
          ).skiedAs;
      for (final name in [
        'Skiroute - Madloch - Zug',
        'Bergerhöh-Skiroute',
        'Schiroute Mausefalle',
        'Ski Route 3',
        'Itinéraire de Pralan / Les Reines',
        'Itineraire',
        'Itinerario Luna',
        'Skiroute - Nesslegg - Schröcken, Schröcken',
        "Piste d'itinéraire",
        'Jean Blanc (itineraire)',
      ]) {
        expect(of(name, ref: '310'), Difficulty.freeride, reason: name);
      }
      for (final name in [
        null,
        '',
        'Skiweg',
        'Route des Crêtes',
        "L'Itinéraire",
        'L’Itinéraire',
      ]) {
        expect(of(name), Difficulty.easy, reason: name);
      }
      expect(of('Skiroute - Mattunjoch, Valfagehrjoch', ref: '90, 85'), Difficulty.easy,
          reason: 'shared with a piste');
      expect(of('Skiroute 7', difficulty: Difficulty.novice), Difficulty.novice);
    });
  });

  test('unmarked difficulty is judged by steepness', () {
    // 0.25 m per metre is 14 degrees: a red piste.
    final map = mapOf(
        lifts: [_east], pistes: [piste('run', _eastRun.line, difficulty: Difficulty.unknown)]);
    final from = at(1000, 1200), to = at(1000, 0);
    Map<Difficulty, double> above(Difficulty limit) =>
        SkiRouter(map).route(from, to, SkierProfile(maxDifficulty: limit))!.aboveLimitM;
    expect(above(Difficulty.easy).keys, [Difficulty.intermediate]);
    expect(above(Difficulty.intermediate), isEmpty);
  });

  test('someone on a lift first rides to the top', () {
    final route = router.route(at(5, 900), at(1000, 0), _anyone, onLiftId: 'west')!;
    expect(_names(route), ['west', 'traverse', 'east-run']);
    expect(route.legs.first.seconds, closeTo(75, 3), reason: 'a quarter of the ride is left');
  });

  test('or to the bottom when they ride down', () {
    final gondola = lift('gondola', [at(0, 0), at(0, 600), at(0, 1200)], twoWay: true);
    final map = mapOf(lifts: [gondola, _east], pistes: [_westRun, _eastRun, _traverse]);
    final router = SkiRouter(map, rideSeconds: (_) => 400);
    final from = at(5, 300);
    final out = router.route(from, at(0, 0), _anyone, onLiftId: 'gondola', down: true)!;
    expect(_names(out), ['gondola']);
    expect(out.seconds, closeTo(100, 5));
    expect(distanceM(out.legs.single.line.last, gondola.bottom), lessThan(1));
    expect(router.route(from, at(0, 0), _anyone, onLiftId: 'gondola')!.seconds, greaterThan(400));
  });

  test('starts off the piste, with the wrong height from the phone', () {
    final route = router.route(at(300, 1160, 1735), at(1000, 0), _anyone);
    expect(_names(route), containsAllInOrder(['traverse', 'east-run']));
  });

  test('is null far away from everything and on an empty map', () {
    expect(router.route(at(9000, 9000), at(0, 0), _anyone), isNull);
    expect(router.route(at(0, 0), at(9000, 9000), _anyone), isNull);
    expect(SkiRouter(SkiMap.empty()).route(at(0, 0), at(5000, 0), _anyone), isNull);
  });

  test('tells why a place is out of reach', () {
    final reach = router.reachFrom(at(1100, 600), _anyone);
    expect(reach.outOfReach(at(1000, 0)), isNull);
    expect(reach.outOfReach(at(0, 0)), OutOfReach.notConnected);
    expect(reach.outOfReach(at(9000, 9000)), OutOfReach.goalOffMap);
    expect(router.reachFrom(at(9000, 9000), _anyone).outOfReach(at(0, 0)), OutOfReach.startOffMap);
  });

  test('walks to the lift from a village and to a hut', () {
    final village = router.route(at(-900, -700, 1470), at(1000, 0), _anyone)!;
    expect(village.legs.first.lift ?? village.legs.first.piste, isNull);
    expect(village.legs.first.seconds, inInclusiveRange(15 * 60, 30 * 60));
    expect(_names(village).skip(1), ['west', 'traverse', 'east-run']);
    final hut = router.route(at(0, 0), at(1100, 1900, 1950), _anyone)!;
    expect(_names(hut).last, isNull);
  });

  test('walks through the village rather than over the mountain', () {
    // Down in the valley, 600 m beside the lift the run leads back to.
    final village = piste('village-run', [at(20, 1190), at(-300, 600), at(-600, 10)]);
    final router = SkiRouter(_map(more: [village]), rideSeconds: (_) => 900);
    final walk = router.route(at(0, 0), at(-600, 0), _anyone)!;
    expect(_names(walk), [null]);
    expect(walk.seconds, inInclusiveRange(8 * 60, 12 * 60));
    // Most would rather ski than save a few minutes on foot.
    final quick = SkiRouter(_map(more: [village]), rideSeconds: (_) => 60);
    expect(_names(quick.route(at(0, 0), at(-600, 0), _anyone)), ['west', 'village-run']);
    // Higher up there may be a gorge between the two.
    final alm = lift('alm', [at(20, 600), at(20, 1190)]);
    final high = SkiRouter(_map(more: [village], lifts: [alm]), rideSeconds: (_) => 900);
    expect(_names(high.route(at(20, 600), at(-300, 600), _anyone)), ['alm', 'village-run']);
  });

  test('gets out of deep snow below the pistes', () {
    // A gully between the two sides, 40 m higher than the valley.
    final route = router.route(at(550, 250, 1540), at(1000, 0), _anyone);
    expect(route, isNotNull);
    expect(route!.seconds, lessThan(20 * 60));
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

  test('goes round the bend of an area, not straight over the ground beside it', () {
    // Down the west side, then along the bottom to the east.
    final area = piste('bend', [
      at(0, 1200), at(100, 1200), at(100, 200), at(1200, 200), //
      at(1200, 0), at(0, 0), at(0, 1200),
    ], isArea: true);
    final middle = piste('middle', [at(50, 300), at(60, 150), at(300, 100)]);
    final router = SkiRouter(mapOf(lifts: [_west, _east], pistes: [area, middle]));
    final route = router.route(at(50, 1150), at(1150, 50), _anyone)!;
    for (final leg in route.legs) {
      for (var i = 1; i < leg.line.length; i++) {
        final a = leg.line[i - 1], b = leg.line[i];
        final half = GeoPoint((a.lat + b.lat) / 2, (a.lon + b.lon) / 2);
        expect(insideRing(half, area.line) || projectOnLine(half, area.line)!.distanceM < 50, isTrue);
      }
    }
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

  group('to a point on a piste', () {
    test('above where one is, takes the lift again', () {
      final reach = router.reachFrom(at(1100, 600), _anyone);
      final goal = router.pointAt(at(1060, 900), reachM: 30);
      final route = reach.routeTo(goal.at, on: goal.pistes)!;
      expect(_names(route), ['east-run', 'east', 'east-run']);
      expect(distanceM(route.legs.last.line.last, goal.at), lessThan(12));
      expect(route.remainingM, 0);
      expect(route.seconds, reach.secondsTo(goal.at, on: goal.pistes));
    });

    test('ends on it and not on the one beside', () {
      // 30 m apart all the way down, each from its own lift.
      final router = SkiRouter(mapOf(lifts: [
        lift('a', [at(-200, 0), at(0, 1200)]),
        lift('b', [at(230, 0), at(30, 1200)]),
      ], pistes: [
        piste('left', [at(0, 1190), at(0, 10)]),
        piste('right', [at(30, 1190), at(30, 10)]),
        piste('over', [at(20, 10), at(230, 0)]),
        piste('back', [at(20, 10), at(-200, 0)]),
      ]));
      final reach = router.reachFrom(at(-200, 0), _anyone);
      for (final (x, name) in [(0.0, 'left'), (30.0, 'right')]) {
        final goal = router.pointAt(at(x, 600), reachM: 10);
        expect(goal.piste?.id, name);
        final route = reach.routeTo(goal.at, on: goal.pistes)!;
        expect(route.legs.last.piste?.id, name);
        expect(distanceM(route.legs.last.line.last, goal.at), lessThan(12));
      }
    });

    test('that is only reached through its upper part', () {
      final router = SkiRouter(_map(more: [
        piste('spur', [at(20, 1200), at(-400, 900), at(-900, 300)]),
      ]));
      final goal = router.pointAt(at(-700, 540), reachM: 30);
      final route = router.reachFrom(at(0, 0), _anyone).routeTo(goal.at, on: goal.pistes)!;
      expect(_names(route), ['west', 'spur']);
      expect(distanceM(route.legs.last.line.last, goal.at), lessThan(12));
    });

    test('drawn as an area', () {
      final router = SkiRouter(_map(more: [
        piste('field', [at(-500, 1210), at(0, 1210), at(0, 300), at(-500, 300), at(-500, 1210)],
            isArea: true),
      ]));
      final goal = router.pointAt(at(-300, 600), reachM: 30);
      expect(goal.piste?.id, 'field');
      final route = router.reachFrom(at(0, 0), _anyone).routeTo(goal.at, on: goal.pistes)!;
      expect(_names(route), ['west', 'field']);
      expect(distanceM(route.legs.last.line.last, goal.at), lessThan(5));
    });

    test('and away from there', () {
      final from = router.pointAt(at(1100, 600), reachM: 30);
      final route = router.reachFrom(from.at, _anyone).routeTo(at(1000, 1200))!;
      expect(_names(route), ['east-run', 'east']);
      expect(distanceM(route.legs.first.line.first, from.at), lessThan(12));
    });
  });

  group('beside the pistes', () {
    test('tells how far it is on foot', () {
      final reach = router.reachFrom(at(0, 0), _anyone);
      final route = reach.routeTo(at(1180, 600))!;
      expect(_names(route).last, isNull);
      expect(route.remainingM, inInclusiveRange(75, 105));
      expect(distanceM(route.leavesPistesAt!, at(1180, 600)), closeTo(route.remainingM, 1));
      expect(reach.routeTo(at(1000, 1200))!.remainingM, 0);
    });

    test('is null too far away, and says so', () {
      final reach = router.reachFrom(at(0, 0), _anyone);
      expect(reach.routeTo(at(9000, 600)), isNull);
      expect(reach.outOfReach(at(9000, 600)), OutOfReach.goalOffMap);
    });
  });

  test('reachFrom agrees with route', () {
    final reach = router.reachFrom(at(0, 0), _anyone);
    expect(reach.secondsTo(at(1000, 0)),
        closeTo(router.route(at(0, 0), at(1000, 0), _anyone)!.seconds, 1e-6));
    expect(reach.secondsTo(at(9000, 0)), isNull);
  });
}
