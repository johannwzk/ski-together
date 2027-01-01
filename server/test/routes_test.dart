import 'dart:convert';

import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/server.dart';
import 'package:test/test.dart';

/// Routes for some of the group, next to one for everybody.
void main() {
  final morning = DateTime.utc(2027, 1, 5, 8);
  late DateTime now;
  late GroupRegistry groups;
  late Caller anna, ben, cleo, dora;

  setUp(() {
    now = morning;
    groups = GroupRegistry(maxGroups: 1, maxMembers: 9, now: () => now);
    final first = groups.create(
      groupName: 'G',
      expiresAt: now.add(const Duration(days: 5)),
      memberName: 'Anna',
      color: 1,
      maxDifficulty: Difficulty.advanced,
    );
    anna = groups.authenticate(first.token)!;
    Caller join(String name) => groups.authenticate(
      groups
          .join(
            code: first.group.inviteCode,
            memberName: name,
            color: 2,
            maxDifficulty: Difficulty.easy,
          )
          .token,
    )!;
    ben = join('Ben');
    cleo = join('Cleo');
    dora = join('Dora');
    groups.setAdmin(anna, cleo.memberId, true);
  });

  const stops = [RouteStop(lat: 47, lon: 10, label: 'Sonnenlift', featureId: 'w1')];
  void share(Caller by, String name, [List<Caller>? people, DateTime? startAt]) => groups.setRoute(
    by,
    name,
    stops,
    startAt: startAt,
    people: people == null ? null : {for (final c in people) c.memberId},
  );
  List<String?> seen([GroupRegistry? from]) => [
    for (final c in [anna, ben, cleo, dora]) (from ?? groups).state(c).route?.name,
  ];
  Set<String>? peopleSeenBy(Caller c) => groups.state(c).route?.people;

  test('without names a route is for everybody, also for who joins later', () {
    share(anna, 'All');
    expect(seen(), ['All', 'All', 'All', 'All']);
    expect(peopleSeenBy(ben), isNull);
    final late = groups.join(
      code: groups.state(anna).inviteCode,
      memberName: 'Emil',
      color: 3,
      maxDifficulty: Difficulty.easy,
    );
    expect(late.group.route!.name, 'All');
  });

  test('two parts of the group have a route each', () {
    share(anna, 'Easy', [anna, ben]);
    share(cleo, 'Hard', [cleo, dora]);
    expect(seen(), ['Easy', 'Easy', 'Hard', 'Hard']);
    expect(peopleSeenBy(ben), {anna.memberId, ben.memberId});
    expect(peopleSeenBy(dora), {cleo.memberId, dora.memberId});
  });

  test('the newest one counts for somebody who is in two', () {
    share(anna, 'Easy', [anna, ben]);
    share(cleo, 'Hard', [cleo, dora, ben]);
    expect(seen(), ['Easy', 'Hard', 'Hard', 'Hard']);
    expect(peopleSeenBy(anna), {anna.memberId});
  });

  test('one for some hides the one for everybody until it ends', () {
    share(anna, 'All');
    share(cleo, 'Hard', [cleo, dora]);
    expect(seen(), ['All', 'All', 'Hard', 'Hard']);
    expect(peopleSeenBy(anna), {anna.memberId, ben.memberId});
    groups.clearRoute(cleo);
    expect(seen(), ['All', 'All', 'All', 'All']);
    expect(peopleSeenBy(anna), isNull);
  });

  test('one for everybody replaces all, and nothing old comes back', () {
    share(anna, 'Easy', [anna, ben]);
    share(cleo, 'All');
    expect(seen(), ['All', 'All', 'All', 'All']);
    groups.clearRoute(anna);
    expect(seen(), [null, null, null, null]);
  });

  test('one for all by name is one for everybody', () {
    share(anna, 'All', [anna, ben, cleo, dora]);
    expect(peopleSeenBy(anna), isNull);
  });

  test('ending mine leaves the others theirs', () {
    share(anna, 'Easy', [anna, ben]);
    share(cleo, 'Hard', [cleo, dora]);
    groups.clearRoute(anna);
    expect(seen(), [null, null, 'Hard', 'Hard']);
  });

  test('only admins, and only for people who are here', () {
    expect(() => share(ben, 'X', [ben]), throwsA(isA<ApiError>()));
    expect(() => groups.setRoute(anna, 'X', stops, people: {'nobody'}), throwsA(isA<ApiError>()));
    groups.setRoute(anna, 'X', stops, people: {'nobody', ben.memberId});
    expect(seen(), [null, 'X', null, null]);
  });

  test('the route of those who left is gone', () {
    share(anna, 'All');
    share(anna, 'Hard', [cleo, dora]);
    groups.leave(dora);
    expect(peopleSeenBy(cleo), {cleo.memberId});
    groups.removeMember(anna, cleo.memberId);
    expect(peopleSeenBy(anna), isNull);
    expect((groups.toJson()['groups'] as List).single['routes'], hasLength(1));
  });

  test("yesterday's one for some no longer hides today's for everybody", () {
    share(anna, 'All', null, morning.add(const Duration(days: 1)));
    share(anna, 'Hard', [cleo, dora]);
    now = now.add(const Duration(hours: 11));
    groups.sweep();
    expect(seen(), ['All', 'All', 'Hard', 'Hard']);
    now = now.add(const Duration(hours: 2));
    groups.sweep();
    expect(seen(), ['All', 'All', 'All', 'All']);
  });

  test('those who see the same share a message', () {
    share(anna, 'Easy', [anna, ben]);
    final states = groups.statesOf(anna.groupId);
    expect(
      [for (final (people, state) in states) (people.length, state.route?.name)],
      [(2, 'Easy'), (2, null)],
    );
    expect(groups.statesOf('unknown'), isEmpty);
  });

  test('a restart keeps them all', () {
    share(anna, 'All');
    share(cleo, 'Hard', [cleo, dora]);
    final again = GroupRegistry(maxGroups: 1, maxMembers: 9, now: () => now)
      ..load((jsonDecode(jsonEncode(groups.toJson())) as Map).cast());
    expect(
      [for (final (_, state) in again.statesOf(anna.groupId)) state.route?.name],
      ['All', 'Hard'],
    );
  });

  test('the file of a server up to 0.4.1 still gives its route', () {
    share(anna, 'All');
    final file = (jsonDecode(jsonEncode(groups.toJson())) as Map).cast<String, Object?>();
    final saved = (file['groups'] as List).single as Map;
    saved['route'] = (saved.remove('routes') as List).single;
    final again = GroupRegistry(maxGroups: 1, maxMembers: 9, now: () => now)..load(file);
    expect(again.statesOf(anna.groupId).single.$2.route!.name, 'All');
  });
}
