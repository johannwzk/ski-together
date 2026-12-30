import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

void main() {
  final map = mapOf(lifts: [
    lift('Westbahn', [at(0, 0), at(0, 1200)]),
    lift('Ostbahn', [at(1000, 0), at(1000, 1200)]),
  ], pistes: [
    piste('West run', [at(20, 1190), at(150, 600), at(20, 10)]),
    piste('East run', [at(1020, 1190), at(1100, 600), at(1020, 10)]),
    piste('Traverse', [at(20, 1200), at(600, 900), at(1090, 640)]),
  ]);
  final router = SkiRouter(map, rideSeconds: (_) => 300);

  test('meets where the ways of both sides come together', () {
    final found = suggestMeetings(router, map, [
      MeetMember(id: 'a', position: at(0, 1200)),
      MeetMember(id: 'b', position: at(1000, 1200)),
    ]);
    expect(found.length, inInclusiveRange(2, 3));
    expect(found.map((s) => s.label), containsAll(['Bottom of Ostbahn']));
    expect(found.map((s) => s.label), isNot(contains('Bottom of Westbahn')),
        reason: 'b cannot get there');
    for (final s in found) {
      final times = s.arrivalSeconds.values.toList()..sort();
      expect(s.arrivalSeconds.keys, unorderedEquals(['a', 'b']));
      expect(s.waitSeconds, closeTo(times.last - times.first, 1e-9));
    }
  });

  test('suggestions are apart from each other and limited', () {
    final all = suggestMeetings(router, map, [MeetMember(id: 'a', position: at(0, 0))], max: 5);
    for (var i = 0; i < all.length; i++) {
      for (var j = 0; j < i; j++) {
        expect(distanceM(all[i].place, all[j].place), greaterThan(250));
      }
    }
    expect(all.first.label, 'Bottom of Westbahn');
    expect(suggestMeetings(router, map, [MeetMember(id: 'a', position: at(0, 0))], max: 1),
        hasLength(1));
  });

  test('counts the rest of a lift ride', () {
    final found = suggestMeetings(router, map, [
      MeetMember(id: 'a', position: at(0, 600), onLiftId: 'Westbahn'),
      MeetMember(id: 'b', position: at(0, 1200)),
    ]);
    expect(found.first.label, 'Top of Westbahn');
    expect(found.first.arrivalSeconds['a'], closeTo(150, 5));
  });

  test('and of a ride down', () {
    final found = suggestMeetings(router, map, [
      MeetMember(id: 'a', position: at(0, 100), onLiftId: 'Westbahn', down: true),
      MeetMember(id: 'b', position: at(0, 0)),
    ]);
    expect(found.first.label, 'Bottom of Westbahn');
    expect(found.first.arrivalSeconds['a'], closeTo(25, 3));
  });

  test('says who still has to get on a lift', () {
    final top = suggestMeetings(router, map, [
      MeetMember(id: 'riding', position: at(0, 600), onLiftId: 'Westbahn'),
      MeetMember(id: 'there', position: at(0, 1200)),
      MeetMember(id: 'below', position: at(0, 0)),
    ]).firstWhere((s) => s.label == 'Top of Westbahn');
    expect(top.needsLift, {'below'});
  });

  test('nobody rides a practice lift only to make the others wait less', () {
    final small = mapOf(lifts: [
      lift('Hauptbahn', [at(0, 0), at(0, 1200)]),
      lift('Tellerlift', [at(60, 0), at(60, 200)], type: LiftType.platter),
    ], pistes: [
      piste('Run', [at(20, 1190), at(150, 600), at(80, 200), at(20, 10)]),
    ]);
    final router = SkiRouter(small, rideSeconds: (l) => l.name == 'Tellerlift' ? 75 : 300);
    final found = suggestMeetings(router, small, [
      MeetMember(id: 'a', position: at(0, 0)),
      MeetMember(id: 'b', position: at(10, 0)),
      MeetMember(id: 'late', position: at(0, 1200)),
    ]);
    expect(found.first.label, startsWith('Bottom of'));
  });

  test('someone out of reach does not keep the others from meeting', () {
    final found = suggestMeetings(router, map, [
      MeetMember(id: 'far', position: at(20000, 20000)),
      MeetMember(id: 'a', position: at(0, 1200)),
      MeetMember(id: 'b', position: at(1000, 1200)),
    ]);
    expect(found, isNotEmpty);
    for (final s in found) {
      expect(s.arrivalSeconds.keys, unorderedEquals(['a', 'b']));
      expect(s.leftOut, {'far': OutOfReach.startOffMap});
    }
  });

  test('nor does someone on a piste that is too hard for them', () {
    final hard = piste('Hard', [at(500, 1190), at(550, 800), at(1010, 60)],
        difficulty: Difficulty.expert);
    final all = mapOf(lifts: map.lifts, pistes: [...map.pistes, hard]);
    final found = suggestMeetings(SkiRouter(all, rideSeconds: (_) => 300), all, [
      MeetMember(
          id: 'careful',
          position: at(550, 700),
          profile: const SkierProfile(maxDifficulty: Difficulty.easy)),
      MeetMember(id: 'b', position: at(1000, 1200)),
    ]);
    expect(found, isNotEmpty);
    expect(found.first.leftOut, isEmpty);
    expect(found.first.aboveLimitM.keys, ['careful']);
    expect(found.first.aboveLimitM['careful']!.keys, [Difficulty.expert]);
  });

  test('a few minutes are worth sparing someone a ski route, half an hour is not', () {
    final map = mapOf(lifts: [
      lift('Talbahn', [at(0, 0), at(0, 1200)]),
    ], pistes: [
      piste('Querfahrt', [at(1000, 1250), at(500, 1220), at(20, 1200)]),
      piste('Skiroute', [at(1000, 1250), at(700, 500), at(20, 10)],
          difficulty: Difficulty.freeride),
    ]);
    List<MeetSuggestion> riding(int minutes) =>
        suggestMeetings(SkiRouter(map, rideSeconds: (_) => minutes * 60), map, [
          MeetMember(id: 'red', position: at(1000, 1250)),
          MeetMember(id: 'below', position: at(0, 0)),
        ]);
    final soon = riding(4).first, late = riding(30).first;
    expect(soon.label, 'Top of Talbahn');
    expect(soon.aboveLimitM, isEmpty);
    expect(late.label, 'Bottom of Talbahn');
    expect(late.aboveLimitM.keys, ['red']);
  });

  test('nor are kilometres of a black piste worth some minutes', () {
    // Down three kilometres to the other, or the other comes up in 24 minutes.
    final map = mapOf(lifts: [
      lift('Talbahn', [at(0, -1800), at(0, 1200)]),
    ], pistes: [
      piste('Querfahrt', [at(300, 1230), at(20, 1200)]),
      piste('Schwarze', [at(300, 1230), at(20, -1790)], difficulty: Difficulty.advanced),
    ]);
    final first = suggestMeetings(SkiRouter(map, rideSeconds: (_) => 20 * 60), map, [
      MeetMember(
          id: 'blue',
          position: at(300, 1230),
          profile: const SkierProfile(maxDifficulty: Difficulty.easy)),
      MeetMember(id: 'below', position: at(0, -1800)),
    ]).first;
    expect(first.label, 'Top of Talbahn');
    expect(first.aboveLimitM, isEmpty);
  });

  test('is empty when there is no common place', () {
    expect(suggestMeetings(router, map, const []), isEmpty);
    expect(
        suggestMeetings(router, map, [
          MeetMember(id: 'a', position: at(0, 0)),
          MeetMember(id: 'far', position: at(20000, 20000)),
        ]),
        isEmpty);
  });

  group('huts', () {
    SkiPlace hut(String? name, GeoPoint point, [PlaceKind kind = PlaceKind.restaurant]) =>
        SkiPlace(id: name ?? 'n1', kind: kind, point: point, name: name);
    SkiMap withPlaces(List<SkiPlace> places) =>
        mapOf(lifts: map.lifts, pistes: map.pistes, places: places);
    final both = [
      MeetMember(id: 'a', position: at(0, 1200)),
      MeetMember(id: 'b', position: at(1000, 1200)),
    ];

    test('are preferred to nameless spots and lift stations beside them', () {
      final alm = hut('Alm', at(1110, 600)), stube = hut('Stube', at(1040, 20));
      final before = suggestMeetings(router, map, both).map((s) => s.label);
      expect(before, containsAllInOrder(['Bottom of Ostbahn', 'Where East run meets Traverse']));
      final found = suggestMeetings(router, withPlaces([alm, stube]), both);
      expect(found.first.hut, alm);
      expect(found.map((s) => s.label), containsAllInOrder(['Alm', 'Stube']));
      expect(found.map((s) => s.label), isNot(contains('Bottom of Ostbahn')));
    });

    test('that are off the way do not push out better places', () {
      final before = suggestMeetings(router, map, both);
      final far = withPlaces([hut('Westalm', at(10, 30))]);
      expect(suggestMeetings(router, far, both).map((s) => s.label), before.map((s) => s.label));
    });

    test('nearest first, without toilets and those nobody knows by name', () {
      final all = withPlaces([
        hut('Talstation', at(1040, 20)),
        hut('Bergstation', at(1030, 1180)),
        hut('Nebenan', at(1040, 1180), PlaceKind.bar),
        hut('WC', at(1020, 1190), PlaceKind.toilets),
        hut(null, at(1020, 1190)),
      ]);
      final found = nearestHuts(router, all, [both.last]);
      expect(found.map((s) => s.label).take(2), unorderedEquals(['Bergstation', 'Nebenan']));
      expect(found.last.label, 'Talstation');
      expect(found, hasLength(3));
      expect(nearestHuts(router, all, both).first.label, 'Talstation');
      expect(nearestHuts(router, map, both), isEmpty);
    });
  });
}
