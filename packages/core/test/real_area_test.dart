import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

/// The router on the real map of See, where nothing is as tidy as in the
/// made-up maps.
void main() {
  final map = decodeSkiMap(
      jsonDecode(File('test/fixtures/see.json').readAsStringSync()) as Map<String, Object?>);
  final router = SkiRouter(map);
  Lift named(String name) => map.lifts.firstWhere((l) => l.name == name);

  test('every lift leads to every other one, in plausible time', () {
    for (final from in map.lifts) {
      final reach = router.reachFrom(from.top, const SkierProfile());
      for (final to in map.lifts) {
        final route = reach.routeTo(to.bottom);
        expect(route, isNotNull, reason: '${from.name} to ${to.name}');
        expect(route!.seconds, lessThan(40 * 60), reason: '${from.name} to ${to.name}');
      }
    }
  });

  test('skis from the top of Versingbahn back to its bottom', () {
    final lift = named('Versingbahn');
    final route = router.route(lift.top, lift.bottom, const SkierProfile())!;
    expect(route.legs.where((l) => l.lift != null), isEmpty);
    expect(route.seconds, inInclusiveRange(3 * 60, 9 * 60));
  });

  test('stays on easy pistes for beginners, or says how much is harder', () {
    const beginner = SkierProfile(maxDifficulty: Difficulty.easy);
    for (final from in map.lifts) {
      final reach = router.reachFrom(from.top, beginner);
      for (final to in map.lifts) {
        final route = reach.routeTo(to.bottom)!;
        if (route.aboveLimitM.isNotEmpty) {
          expect(route.aboveLimitM.keys.map((d) => d.index), everyElement(greaterThan(1)));
          continue;
        }
        for (final leg in route.legs) {
          final difficulty = leg.piste?.difficulty;
          if (difficulty == null || difficulty == Difficulty.unknown) continue;
          expect(difficulty.index, lessThanOrEqualTo(Difficulty.easy.index));
        }
      }
    }
  });

  test('suggests places with names for a group spread over the area', () {
    final found = suggestMeetings(router, map, [
      MeetMember(id: 'a', position: named('Versingbahn').top),
      MeetMember(id: 'b', position: named('Medrigjochbahn').top),
      MeetMember(id: 'c', position: named('Zeinisbahn').bottom, onLiftId: named('Zeinisbahn').id),
    ]);
    expect(found, hasLength(3));
    expect(found.first.arrivalSeconds.values, everyElement(lessThan(30 * 60)));
  });
}
