import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/server.dart';
import 'package:test/test.dart';

void main() {
  const here = GeoPoint(47.05, 10.6, 2100);
  late DateTime now;
  late GroupRegistry groups;
  late Caller anna, ben;

  Member member(Caller c) => groups.state(anna).members.singleWhere((m) => m.id == c.memberId);
  Matcher refused(int status) => throwsA(isA<ApiError>().having((e) => e.status, 'status', status));

  GroupRegistry registry() => GroupRegistry(maxGroups: 5, maxMembers: 5, now: () => now);

  setUp(() {
    now = DateTime.utc(2027, 1, 5, 12);
    groups = registry();
    final a = groups.create(
      groupName: 'G',
      expiresAt: now.add(const Duration(days: 5)),
      memberName: 'Anna',
      color: 1,
      maxDifficulty: Difficulty.advanced,
    );
    final b = groups.join(
      code: a.group.inviteCode,
      memberName: 'Ben',
      color: 2,
      maxDifficulty: Difficulty.easy,
    );
    anna = groups.authenticate(a.token)!;
    ben = groups.authenticate(b.token)!;
  });

  test('the newest message of a member replaces the one before', () {
    groups.sendMessage(ben, MessageKind.waiting, null);
    final first = member(ben).message!;
    groups.sendMessage(ben, MessageKind.comeToMe, here);
    final second = member(ben).message!;
    expect(second.id, isNot(first.id));
    expect((second.kind, second.place, second.at), (MessageKind.comeToMe, here, now));
    expect(member(anna).message, isNull);

    groups.clearMessage(ben);
    expect(member(ben).message, isNull);
  });

  test('a second tap is not a second message', () {
    groups.sendMessage(ben, MessageKind.waiting, null);
    final first = member(ben).message!, news = groups.newsOf(anna);
    for (var i = 0; i < 10; i++) {
      now = now.add(const Duration(seconds: 2));
      groups.sendMessage(ben, MessageKind.waiting, null);
    }
    expect((member(ben).message!.id, groups.newsOf(anna)), (first.id, news));
    now = now.add(const Duration(minutes: 1));
    groups.sendMessage(ben, MessageKind.waiting, null);
    expect(member(ben).message!.id, isNot(first.id));
  });

  test('what somebody does now goes after five minutes, the rest after half an hour', () {
    for (final (kind, minutes) in [
      (MessageKind.goingOn, 5),
      (MessageKind.onMyWay, 5),
      (MessageKind.waiting, 30),
      (MessageKind.onBreak, 30),
      (MessageKind.comeToMe, 30),
    ]) {
      now = now.add(const Duration(minutes: 10));
      groups.sendMessage(ben, kind, null);
      now = now.add(Duration(minutes: minutes));
      groups.sweep();
      expect(member(ben).message?.kind, kind);
      final news = groups.newsOf(anna);
      now = now.add(const Duration(seconds: 1));
      groups.sweep();
      expect(member(ben).message, isNull, reason: kind.name);
      expect(groups.newsOf(anna), greaterThan(news), reason: 'phones in pockets take it away');
    }
  });

  test('whoever needs help goes on seeing who is on the way', () {
    groups.sendMessage(ben, MessageKind.onMyWay, null);
    now = now.add(const Duration(minutes: 3));
    groups.callForHelp(anna, HelpCall(id: 'h', at: now, place: here));
    now = now.add(const Duration(minutes: 3));
    groups.sweep();
    expect(member(ben).message, isNull, reason: 'it was said before the call');

    groups.sendMessage(ben, MessageKind.onMyWay, null);
    now = now.add(const Duration(minutes: 20));
    groups.sweep();
    expect(member(ben).message?.kind, MessageKind.onMyWay);
    groups.endHelp(anna, 'h');
    groups.sweep();
    expect(member(ben).message, isNull);
  });

  group('a message of somebody who stays', () {
    /// Ben is [north] metres from the place, and doing [kind].
    void benIs(ActivityKind? kind, double north, {double? speed, double? accuracy}) {
      now = now.add(const Duration(seconds: 20));
      groups.setPosition(
        ben,
        LivePosition(
          lat: here.lat + north / 111195,
          lon: here.lon,
          time: now,
          speed: speed,
          accuracy: accuracy,
          activity: kind == null ? null : Activity(kind: kind),
        ),
      );
    }

    test('goes when they ski on or take the lift', () {
      for (final moving in [ActivityKind.run, ActivityKind.lift]) {
        for (final kind in [MessageKind.waiting, MessageKind.onBreak, MessageKind.comeToMe]) {
          now = now.add(const Duration(minutes: 10));
          benIs(ActivityKind.rest, 0);
          groups.sendMessage(ben, kind, null);
          benIs(moving, 100);
          expect(member(ben).message?.kind, kind, reason: 'a few metres to the others');
          final news = groups.newsOf(anna);
          benIs(moving, 200);
          expect(member(ben).message, isNull);
          expect(groups.newsOf(anna), greaterThan(news));
        }
      }
    });

    test('stays while the GPS wanders, and when they walk to the hut', () {
      benIs(ActivityKind.rest, 0);
      groups.sendMessage(ben, MessageKind.onBreak, null);
      benIs(ActivityKind.rest, 400, accuracy: 300);
      benIs(ActivityKind.unknown, -300);
      benIs(ActivityKind.rest, 50);
      benIs(ActivityKind.run, 250, accuracy: 100);
      expect(member(ben).message?.kind, MessageKind.onBreak);
    });

    test('said on the way, it counts from where they stop', () {
      benIs(ActivityKind.lift, 0);
      groups.sendMessage(ben, MessageKind.waiting, null);
      benIs(ActivityKind.lift, 800);
      benIs(ActivityKind.run, 1000);
      expect(member(ben).message?.kind, MessageKind.waiting);
      benIs(ActivityKind.rest, 1100);
      benIs(ActivityKind.run, 1000);
      expect(member(ben).message?.kind, MessageKind.waiting);
      benIs(ActivityKind.run, 800);
      expect(member(ben).message, isNull);
    });

    test('goes too without the app, which sends no activity', () {
      benIs(null, 0, speed: 0);
      groups.sendMessage(ben, MessageKind.waiting, null);
      benIs(null, 200, speed: 1.2);
      expect(member(ben).message?.kind, MessageKind.waiting);
      benIs(null, 500, speed: 9);
      expect(member(ben).message, isNull);
    });

    test('moving on and on my way are not about a place', () {
      for (final kind in [MessageKind.goingOn, MessageKind.onMyWay]) {
        benIs(ActivityKind.rest, 0);
        groups.sendMessage(ben, kind, null);
        benIs(ActivityKind.run, 900);
        expect(member(ben).message?.kind, kind);
      }
    });
  });

  test('nobody can flood the others, and help is never held up by messages', () {
    for (final kind in MessageKind.values.take(4)) {
      groups.sendMessage(ben, kind, null);
    }
    expect(() => groups.sendMessage(ben, MessageKind.waiting, null), refused(429));
    groups.callForHelp(ben, HelpCall(id: 'h1', at: now, place: here));
    groups.sendMessage(anna, MessageKind.onMyWay, null);
    now = now.add(const Duration(minutes: 2));
    groups.sendMessage(ben, MessageKind.waiting, null);
  });

  test('a call for help sent again is the same call, at the place of now', () {
    final called = now;
    groups.callForHelp(ben, HelpCall(id: 'h1', at: now));
    final news = groups.newsOf(anna);
    for (var i = 0; i < 20; i++) {
      now = now.add(const Duration(seconds: 30));
      groups.callForHelp(ben, HelpCall(id: 'h1', at: now, place: here, accuracy: 8));
    }
    final help = member(ben).help!;
    expect((help.id, help.at, help.place, help.accuracy), ('h1', called, here, 8));
    expect(groups.newsOf(anna), news);
  });

  test('help taken back stays taken back, even if an older request arrives late', () {
    final call = HelpCall(id: 'h1', at: now, place: here);
    groups.callForHelp(ben, call);
    groups.endHelp(ben, 'h1');
    groups.callForHelp(ben, call);
    expect(member(ben).help, isNull);
    groups.callForHelp(ben, HelpCall(id: 'h2', at: now));
    groups.endHelp(ben, 'h1');
    expect(member(ben).help!.id, 'h2');
  });

  test('a call keeps the time it was made, unless the clock is wrong', () {
    final before = now.subtract(const Duration(minutes: 20));
    groups.callForHelp(ben, HelpCall(id: 'h1', at: before));
    expect(member(ben).help!.at, before);
    groups.callForHelp(ben, HelpCall(id: 'h2', at: now.add(const Duration(hours: 3))));
    expect(member(ben).help!.at, now);
  });

  test('the news number changes with what a phone in a pocket has to know', () {
    var last = groups.newsOf(anna);
    void changes(void Function() what, {bool news = true}) {
      now = now.add(const Duration(minutes: 3));
      what();
      expect(groups.newsOf(anna), news ? greaterThan(last) : last);
      last = groups.newsOf(anna);
    }

    changes(() => groups.setMeet(ben, 47, 10, 'Hut', null));
    changes(() => groups.clearMeet(ben));
    changes(() => groups.sendMessage(ben, MessageKind.waiting, null));
    changes(() => groups.clearMessage(ben));
    changes(() => groups.callForHelp(ben, HelpCall(id: 'h', at: now)));
    changes(() => groups.endHelp(ben, 'h'));
    changes(() => groups.setPosition(ben, LivePosition(lat: 1, lon: 2, time: now)), news: false);
    changes(() => groups.updateMe(ben, name: 'Benno'), news: false);
  });

  test('a restart keeps them, but never writes down where somebody was', () {
    groups.sendMessage(ben, MessageKind.comeToMe, here);
    groups.callForHelp(ben, HelpCall(id: 'h1', at: now, place: here, accuracy: 5));
    final json = groups.toJson();
    expect('$json', isNot(contains('47.05')));

    final again = registry()..load(json);
    final state = again.preview(groups.state(anna).inviteCode);
    final b = state.members.last;
    expect((b.message!.kind, b.message!.place), (MessageKind.comeToMe, null));
    expect((b.help!.id, b.help!.place), ('h1', null));
    expect(state.canMessage, isTrue);
  });
}
