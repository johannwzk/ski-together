import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/server.dart';
import 'package:test/test.dart';

void main() {
  var now = DateTime.utc(2027, 1, 5, 12);
  late GroupRegistry groups;

  setUp(() {
    now = DateTime.utc(2027, 1, 5, 12);
    groups = GroupRegistry(maxGroups: 2, maxMembers: 2, now: () => now);
  });

  Membership create({Duration lasts = const Duration(hours: 10)}) => groups.create(
        groupName: 'G',
        expiresAt: now.add(lasts),
        memberName: 'A',
        color: 1,
        maxDifficulty: Difficulty.advanced,
      );

  test('expired groups disappear with everything in them', () {
    final ended = <String>[];
    groups.onEnded = ended.add;
    final a = create();
    now = now.add(const Duration(hours: 11));
    expect(groups.authenticate(a.token), isNull);
    groups.sweep();
    expect(ended, [a.group.id]);
    expect(groups.toJson()['groups'], isEmpty);
  });

  test('positions are forgotten after six hours', () {
    final a = create();
    final caller = groups.authenticate(a.token)!;
    groups.setPosition(caller, LivePosition(lat: 1, lon: 2, time: now));
    now = now.add(const Duration(hours: 7));
    groups.sweep();
    expect(groups.state(caller).members.single.position, isNull);
  });

  test('a phone clock running ahead is corrected', () {
    final a = create();
    final caller = groups.authenticate(a.token)!;
    groups.setPosition(
        caller, LivePosition(lat: 1, lon: 2, time: now.add(const Duration(hours: 3))));
    expect(groups.state(caller).members.single.position!.time, now);
  });

  test('limits: lifetime, groups, members', () {
    expect(() => create(lasts: const Duration(days: 15)), throwsA(isA<ApiError>()));
    expect(() => create(lasts: Duration.zero), throwsA(isA<ApiError>()));
    final a = create();
    create();
    expect(create, throwsA(isA<ApiError>()));
    void join() => groups.join(
        code: a.group.inviteCode, memberName: 'B', color: 2, maxDifficulty: Difficulty.easy);
    join();
    expect(join, throwsA(isA<ApiError>()));
  });
}
