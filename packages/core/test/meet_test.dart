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

  test('is empty when there is no common place', () {
    expect(suggestMeetings(router, map, const []), isEmpty);
    expect(
        suggestMeetings(router, map, [
          MeetMember(id: 'a', position: at(0, 0)),
          MeetMember(id: 'far', position: at(20000, 20000)),
        ]),
        isEmpty);
  });
}
