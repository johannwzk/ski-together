import 'dart:convert';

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

  test('a place shared from the browser is forgotten after ten minutes', () {
    final a = create();
    final b = groups.join(
      code: a.group.inviteCode,
      memberName: 'B',
      color: 2,
      maxDifficulty: Difficulty.easy,
      follower: true,
    );
    final anna = groups.authenticate(a.token)!;
    final ben = groups.authenticate(b.token)!;
    List<bool> known() => [for (final m in groups.state(anna).members) m.position != null];
    for (final caller in [anna, ben]) {
      groups.setPosition(caller, LivePosition(lat: 1, lon: 2, time: now));
    }
    now = now.add(const Duration(minutes: 9));
    groups.sweep();
    expect(known(), [true, true]);
    now = now.add(const Duration(minutes: 2));
    groups.sweep();
    expect(known(), [true, false]);
  });

  test('passes on everything a position says', () {
    final caller = groups.authenticate(create().token)!;
    final sent = LivePosition(
      lat: 1,
      lon: 2,
      time: now,
      ele: 2000,
      speed: 5,
      accuracy: 4,
      battery: 80,
      activity: const Activity(kind: ActivityKind.lift, featureId: 'l1', down: true),
      pace: 1.3,
      batterySaver: true,
      possibleAccident: true,
    );
    groups.setPosition(caller, sent);
    expect(groups.state(caller).members.single.position!.toJson(), sent.toJson());
  });

  test('a phone clock running ahead is corrected', () {
    final a = create();
    final caller = groups.authenticate(a.token)!;
    groups.setPosition(
      caller,
      LivePosition(lat: 1, lon: 2, time: now.add(const Duration(hours: 3))),
    );
    expect(groups.state(caller).members.single.position!.time, now);
  });

  test('limits: lifetime, groups, members', () {
    expect(() => create(lasts: const Duration(days: 15)), throwsA(isA<ApiError>()));
    expect(() => create(lasts: Duration.zero), throwsA(isA<ApiError>()));
    final a = create();
    create();
    expect(create, throwsA(isA<ApiError>()));
    void join() => groups.join(
      code: a.group.inviteCode,
      memberName: 'B',
      color: 2,
      maxDifficulty: Difficulty.easy,
    );
    join();
    expect(join, throwsA(isA<ApiError>()));
  });

  group('admins', () {
    late Membership anna, ben;
    late Caller annaCall, benCall;
    Member member(String id) => groups.state(annaCall).members.singleWhere((m) => m.id == id);

    setUp(() {
      anna = create();
      ben = groups.join(
        code: anna.group.inviteCode,
        memberName: 'B',
        color: 2,
        maxDifficulty: Difficulty.easy,
      );
      annaCall = groups.authenticate(anna.token)!;
      benCall = groups.authenticate(ben.token)!;
    });

    final notAdmin = throwsA(isA<ApiError>().having((e) => e.code, 'code', 'not_admin'));

    test('the creator is one and can appoint others', () {
      expect(member(anna.memberId).admin, isTrue);
      expect(member(ben.memberId).admin, isFalse);
      expect(() => groups.updateGroup(benCall, name: 'X'), notAdmin);
      expect(() => groups.setRoute(benCall, 'Tour', const []), notAdmin);
      expect(() => groups.removeMember(benCall, anna.memberId), notAdmin);
      expect(() => groups.endGroup(benCall), notAdmin);
      groups.setAdmin(annaCall, ben.memberId, true);
      expect(groups.updateGroup(benCall, name: 'X').name, 'X');
    });

    test('leave someone out for a while, for at most half a day', () {
      groups.updateGroup(annaCall, expiresAt: now.add(const Duration(days: 3)));
      expect(() => groups.setAway(benCall, anna.memberId, true), notAdmin);
      groups.setAway(annaCall, ben.memberId, true);
      expect(member(ben.memberId).awaySince, now);
      groups.updateMe(benCall, away: false);
      expect(member(ben.memberId).away, isFalse);
      groups.updateMe(benCall, away: true);
      now = now.add(const Duration(hours: 13));
      groups.sweep();
      expect(member(ben.memberId).away, isFalse);
    });

    test('there is always one', () {
      expect(() => groups.setAdmin(annaCall, anna.memberId, false), throwsA(isA<ApiError>()));
      groups.leave(annaCall);
      expect(groups.state(benCall).members.single.admin, isTrue);
    });

    test('a removed person is out and the old invite is useless', () {
      final removed = <String>[];
      groups.onRemoved = (_, id) => removed.add(id);
      final old = anna.group.inviteCode;
      final state = groups.removeMember(annaCall, ben.memberId);
      expect(removed, [ben.memberId]);
      expect(state.members, hasLength(1));
      expect(groups.authenticate(ben.token), isNull);
      expect(() => groups.preview(old), throwsA(isA<ApiError>()));
      expect(groups.preview(state.inviteCode).id, anna.group.id);
    });

    test('survive a restart, together with the route', () {
      groups.setRoute(annaCall, 'Tour', const [
        RouteStop(lat: 47, lon: 10, label: 'Medrigjochbahn', featureId: 'w1'),
      ], startAt: now.add(const Duration(hours: 1)));
      final again = GroupRegistry(maxGroups: 2, maxMembers: 2, now: () => now)
        ..load((jsonDecode(jsonEncode(groups.toJson())) as Map).cast());
      final state = again.state(again.authenticate(anna.token)!);
      expect(state.route!.stops.single.featureId, 'w1');
      expect(state.route!.startAt, now.add(const Duration(hours: 1)));
      expect([for (final m in state.members) m.admin], [true, false]);
    });
  });
}
