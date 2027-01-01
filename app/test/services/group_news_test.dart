import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/group_notices.dart';
import 'package:skitogether/group/help_outbox.dart';
import 'package:skitogether/group/membership.dart';
import 'package:skitogether/recording/group_news.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

void main() {
  late AppDb db;
  late DateTime clock;
  late GroupNews news;
  late GroupState group;
  late bool reception;
  late bool watched;
  late bool member;
  late int asked;
  late HelpOutbox help;
  late ToldNotices notices;

  GroupState state({MeetPoint? meet, bool away = false, GroupMessage? message, HelpCall? call}) =>
      GroupState(
        id: 'g',
        name: 'Crew',
        inviteCode: 'code',
        expiresAt: t0.add(const Duration(hours: 9)),
        members: [
          Member(id: 'me', name: 'Alex', color: 1, awaySince: away ? t0 : null),
          Member(id: 'l', name: 'Lena', color: 2, message: message, help: call),
        ],
        meet: meet,
      );

  MeetPoint at(String label, {String by = 'l', double lat = 47}) =>
      MeetPoint(lat: lat, lon: 10, label: label, byMemberId: by, setAt: clock);

  void saw(GroupState group) => StoredMembership(
    server: Uri.parse('https://ski.example'),
    memberId: 'me',
    token: 'token',
    group: group,
    updatedAt: clock,
  ).write(db);

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    clock = t0;
    reception = true;
    watched = false;
    asked = 0;
    member = true;
    notices = ToldNotices();
    group = state();
    saw(group);
    final client = MockClient((request) async {
      asked++;
      if (!reception) throw http.ClientException('no reception');
      if (!member) return http.Response('{"error":"unauthorized"}', 401);
      return http.Response(jsonEncode(group.toJson()), 200);
    });
    help = HelpOutbox(db: db, client: client, now: () => clock);
    news = GroupNews(
      db: db,
      recorder: Recorder(db: db, source: FakeGps(), now: () => clock),
      now: () => clock,
      watched: () => watched,
      notices: notices,
      help: help,
      client: client,
    );
  });

  List<String> told() => notices.told;

  Future<void> pass(int seconds, {int? positionEvery}) async {
    for (var i = 1; i <= seconds; i++) {
      clock = clock.add(const Duration(seconds: 1));
      news.tick();
      if (positionEvery != null && i % positionEvery == 0) news.onPositionSent();
      await pumpEventQueue(times: 5);
    }
  }

  test('tells once that a meeting point was set, moved and cancelled', () async {
    await pass(70);
    expect(told(), isEmpty);
    group = state(meet: at('Gratli'));
    await pass(300);
    group = state(meet: at('Medrig', lat: 47.1));
    await pass(300);
    group = state();
    await pass(300);
    expect(told(), [
      'Lena: meet at Gratli',
      '-',
      'Lena: now meet at Medrig',
      '-',
      '(Meeting point cancelled)',
    ]);
  });

  test('says nothing about one that was there before, or is set once more', () async {
    group = state(meet: at('Gratli'));
    saw(group);
    await pass(100);
    group = state(meet: at('Gratli', by: 'me'));
    await pass(100);
    group = state(meet: at('Gratli'));
    await pass(100);
    expect(told(), isEmpty);
  });

  test('the way there is told, also when the phone’s clock is wrong', () async {
    final gps = FakeGps(), texts = _Texts();
    final recorder = Recorder(db: db, source: gps, now: () => clock);
    addTearDown(recorder.dispose);
    const gondola = Lift(
      id: 'g',
      type: LiftType.gondola,
      line: [GeoPoint(47, 10, 1000), GeoPoint(47.02, 10, 1500)],
    );
    db.createSession(name: 'Day', start: clock);
    recorder
      ..setMap(SkiMap(areas: const [], lifts: const [gondola], pistes: const []))
      ..sync();
    news = GroupNews(
      db: db,
      recorder: recorder,
      now: () => clock,
      watched: () => false,
      notices: texts,
      help: help,
      client: MockClient((_) async => http.Response(jsonEncode(group.toJson()), 200)),
    );
    Future<String> textOf(String label) async {
      group = state(meet: at(label, lat: 47.02));
      final before = texts.said.length;
      await pass(70);
      for (var i = 0; i < 100 && texts.said.length == before; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return texts.said.last;
    }

    gps.emit(
      TrackPoint(time: clock.subtract(const Duration(hours: 1)), lat: 47, lon: 10, ele: 1000),
    );
    expect(await textOf('Top'), contains('min for you'));
    for (var i = 0; i < 601; i++) {
      recorder.tick();
    }
    expect(await textOf('Summit'), isNot(contains('min for you')));
  });

  test('yesterday’s meeting point is neither cancelled nor moved', () async {
    group = state(meet: at('Gratli'));
    saw(group);
    clock = clock.add(const Duration(days: 1));
    await pass(70);
    group = state();
    await pass(100);
    expect(told().where((t) => t != '-'), isEmpty);

    group = state(meet: at('Gratli'));
    saw(group);
    clock = clock.add(const Duration(days: 1));
    group = state(meet: at('Medrig', lat: 47.1));
    await pass(100);
    expect(told().where((t) => t != '-'), ['Lena: meet at Medrig']);
  });

  test('does not tell me what I set myself', () async {
    group = state(meet: at('Gratli', by: 'me'));
    await pass(100);
    expect(told().where((t) => t != '-'), isEmpty);
  });

  test('leaves alone who sits out, but not once they are back', () async {
    group = state(meet: at('Gratli'), away: true);
    await pass(100);
    expect(told(), isEmpty);
    group = state(meet: at('Gratli'));
    await pass(100);
    expect(told(), ['Lena: meet at Gratli']);
  });

  test('tells it after a time without reception, and only how it is by then', () async {
    reception = false;
    group = state(meet: at('Gratli'));
    await pass(600, positionEvery: 1000);
    expect(told(), isEmpty);
    group = state(meet: at('Medrig', lat: 47.1));
    reception = true;
    await pass(31);
    expect(told(), ['Lena: meet at Medrig']);
  });

  test('leaves it to the screen while somebody looks, and does not repeat it', () async {
    await pass(1);
    watched = true;
    final before = asked;
    group = state(meet: at('Gratli'));
    await pass(200, positionEvery: 10);
    expect(asked, before);
    saw(group);
    watched = false;
    await pass(200);
    expect(told(), isEmpty);
  });

  test('ignores an answer that is older than what a screen has heard', () async {
    final old = StoredMembership.read(db)!;
    saw(state(meet: at('Gratli')));
    final asked = clock.subtract(const Duration(seconds: 1));
    final before = StoredMembership.setGroup(db, old.token, state(), asked: asked, now: clock);
    expect(before, isNull);
    expect(StoredMembership.read(db)!.group.meet!.label, 'Gratli');
  });

  test('asks at most twice a minute, and no more than once besides the positions', () async {
    await pass(1);
    asked = 0;
    await pass(600, positionEvery: 10);
    expect(asked, inInclusiveRange(15, 20));
    asked = 0;
    await pass(600, positionEvery: 60);
    expect(asked, inInclusiveRange(9, 11));
  });

  test('a server that counts its news is asked only when there are some', () async {
    await pass(1);
    news.onPositionSent(7);
    await pumpEventQueue();
    asked = 0;
    for (var i = 0; i < 60; i++) {
      await pass(10);
      news.onPositionSent(7);
    }
    expect(asked, 0);
    group = state(meet: at('Gratli'));
    news.onPositionSent(8);
    await pumpEventQueue();
    expect((asked, told().last), (1, 'Lena: meet at Gratli'));
  });

  GroupMessage message(String id, MessageKind kind) =>
      GroupMessage(id: id, kind: kind, at: clock, place: const GeoPoint(47, 10));
  HelpCall call(String id) => HelpCall(id: id, at: clock);

  test('messages are told once each, and taken away when they are over', () async {
    group = state(message: message('1', MessageKind.waiting));
    await pass(200);
    group = state(message: message('2', MessageKind.waiting));
    await pass(200);
    group = state();
    await pass(200);
    expect(told(), [
      'l message: Lena is waiting for you',
      'l message: -',
      'l message: Lena is waiting for you',
      'l message: -',
    ]);
  });

  test('a call that is over leaves a quiet notice', () async {
    group = state(call: call('1'));
    await pass(200);
    group = state();
    await pass(200);
    expect(told(), [
      'l help: Lena needs help',
      'l help: -',
      'l helpOver: The call for help from Lena is over',
    ]);
  });

  test('who sits out hears calls for help only, and the meeting point later', () async {
    group = state(
      away: true,
      meet: at('Gratli'),
      call: call('1'),
      message: message('1', MessageKind.onBreak),
    );
    await pass(200);
    expect(told(), ['l help: Lena needs help']);
    group = state(meet: at('Gratli'), call: call('1'));
    await pass(200);
    expect(told(), ['l help: Lena needs help', 'l message: -', 'Lena: meet at Gratli']);
  });

  test('an old message is not told after a time without reception', () async {
    group = state(message: message('1', MessageKind.waiting), call: call('1'));
    reception = false;
    await pass(1);
    clock = clock.add(const Duration(minutes: 40));
    reception = true;
    await pass(100);
    expect(told(), ['l help: Lena needs help']);
  });

  test('who is on the way to me is told late too, other short messages are not', () async {
    Future<void> after(int minutes, MessageKind kind, {required bool inNeed}) async {
      final now = clock;
      group = GroupState(
        id: 'g',
        name: 'Crew',
        inviteCode: 'code',
        expiresAt: t0.add(const Duration(hours: 9)),
        members: [
          Member(id: 'me', name: 'Alex', color: 1, help: inNeed ? call('1') : null),
          Member(id: 'l', name: 'Lena', color: 2, message: message('$now', kind)),
        ],
      );
      reception = false;
      await pass(1);
      clock = clock.add(Duration(minutes: minutes));
      reception = true;
      await pass(200);
    }

    await after(8, MessageKind.goingOn, inNeed: true);
    await after(8, MessageKind.onMyWay, inNeed: false);
    expect(told().where((t) => !t.endsWith('-')), isEmpty);
    await after(8, MessageKind.onMyWay, inNeed: true);
    expect(told().last, 'l message: Lena is on the way');
  });

  test('my own message and call are not told', () async {
    group = GroupState(
      id: 'g',
      name: 'Crew',
      inviteCode: 'code',
      expiresAt: t0.add(const Duration(hours: 9)),
      members: [
        Member(
          id: 'me',
          name: 'Alex',
          color: 1,
          help: call('1'),
          message: message('1', MessageKind.waiting),
        ),
      ],
    );
    await pass(200);
    expect(told(), isEmpty);
  });

  test('without the group its notices go, and I hear that my own call is not seen', () async {
    group = state(meet: at('Gratli'), message: message('1', MessageKind.waiting), call: call('1'));
    await pass(2);
    help.call(const GeoPoint(47, 10), 5);
    notices.told.clear();
    member = false;
    await pass(400);
    expect(told(), [
      'l message: -',
      'l help: -',
      '-',
      'me helpLost: Your friends no longer see your call for help',
    ]);
    expect(help.read()!.lost, isTrue);
  });

  test('a screen on the friends keeps all but calls for help quiet', () {
    List<String> tell(GroupState before, GroupState after) {
      final notices = ToldNotices();
      changesIn(
        before,
        after,
        myId: 'me',
        now: clock,
        watching: true,
      ).forEach((change) => change.show(notices));
      return notices.told;
    }

    final all = state(
      meet: at('Gratli'),
      message: message('1', MessageKind.waiting),
      call: call('1'),
    );
    expect(tell(state(), all), ['l help: Lena needs help']);
    expect(tell(all, state()), [
      'l help: -',
      'l helpOver: The call for help from Lena is over',
      'l message: -',
      '-',
    ]);
  });

  test('words', () {
    final meet = at('Gratli');
    final none = at('Meeting point');
    expect(meetNotice(meet, 'Lena', way: const Duration(minutes: 12)).text, 'About 12 min for you');
    expect(
      meetNotice(meet, 'Lena', way: const Duration(minutes: 71)).text,
      'About 1 h 11 min for you',
    );
    expect(meetNotice(none, 'Lena').title, 'Lena set a meeting point');
    expect(meetNotice(meet, null, moved: true).title, 'Now meet at Gratli');
  });
}

/// Writes down what the notices say.
class _Texts implements GroupNotices {
  final List<String> said = [];

  @override
  void show(GroupNotice n) => said.add(n.text);

  @override
  void clear(GroupNoticeKind kind, {String? memberId}) {}
}
