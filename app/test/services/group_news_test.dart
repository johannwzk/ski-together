import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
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
  late int asked;

  /// Titles of the notices, quiet ones in brackets, "-" for taken away.
  late List<String> told;

  GroupState state({MeetPoint? meet, bool away = false, GroupMessage? message, HelpCall? help}) =>
      GroupState(
    id: 'g',
    name: 'Crew',
    inviteCode: 'code',
    expiresAt: t0.add(const Duration(hours: 9)),
    members: [
      Member(id: 'me', name: 'Alex', color: 1, awaySince: away ? t0 : null),
      Member(id: 'l', name: 'Lena', color: 2, message: message, help: help),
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
    told = [];
    group = state();
    saw(group);
    news = GroupNews(
      db: db,
      recorder: Recorder(db: db, source: FakeGps(), now: () => clock),
      now: () => clock,
      watched: () => watched,
      show: (n) => told.add(
        n == null
            ? '-'
            : n.loud
            ? n.title
            : '(${n.title})',
      ),
      showMember: (id, kind, n) => told.add('$id ${kind.name}: ${n?.title ?? '-'}'),
      client: MockClient((request) async {
        asked++;
        if (!reception) throw http.ClientException('no reception');
        return http.Response(jsonEncode(group.toJson()), 200);
      }),
    );
  });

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
    expect(told, isEmpty);
    group = state(meet: at('Gratli'));
    await pass(300);
    group = state(meet: at('Medrig', lat: 47.1));
    await pass(300);
    group = state();
    await pass(300);
    expect(told, ['Lena: meet at Gratli', 'Lena: now meet at Medrig', '(Meeting point cancelled)']);
  });

  test('says nothing about one that was there before, or is set once more', () async {
    group = state(meet: at('Gratli'));
    saw(group);
    await pass(100);
    group = state(meet: at('Gratli', by: 'me'));
    await pass(100);
    group = state(meet: at('Gratli'));
    await pass(100);
    expect(told, isEmpty);
  });

  test('does not tell me what I set myself', () async {
    group = state(meet: at('Gratli', by: 'me'));
    await pass(100);
    expect(told.where((t) => t != '-'), isEmpty);
  });

  test('leaves alone who sits out, but not once they are back', () async {
    group = state(meet: at('Gratli'), away: true);
    await pass(100);
    expect(told, isEmpty);
    group = state(meet: at('Gratli'));
    await pass(100);
    expect(told, ['Lena: meet at Gratli']);
  });

  test('tells it after a time without reception, and only how it is by then', () async {
    reception = false;
    group = state(meet: at('Gratli'));
    await pass(600, positionEvery: 1000);
    expect(told, isEmpty);
    group = state(meet: at('Medrig', lat: 47.1));
    reception = true;
    await pass(31);
    expect(told, ['Lena: meet at Medrig']);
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
    expect(told, isEmpty);
  });

  test('takes the notice away when the group is left', () async {
    group = state(meet: at('Gratli'));
    await pass(2);
    StoredMembership.clear(db);
    news.reload();
    expect(told, ['Lena: meet at Gratli', '-']);
  });

  test('takes the notice away when a screen heard that it was cancelled', () async {
    group = state(meet: at('Gratli'));
    await pass(2);
    group = state();
    saw(group);
    await pass(70);
    expect(told, ['Lena: meet at Gratli', '-']);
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
    expect((asked, told.last), (1, 'Lena: meet at Gratli'));
  });

  GroupMessage message(String id, MessageKind kind) =>
      GroupMessage(id: id, kind: kind, at: clock, place: const GeoPoint(47, 10));
  HelpCall help(String id) => HelpCall(id: id, at: clock);

  test('messages are told once each, and taken away when they are over', () async {
    group = state(message: message('1', MessageKind.waiting));
    await pass(200);
    group = state(message: message('2', MessageKind.waiting));
    await pass(200);
    group = state();
    await pass(200);
    expect(told, [
      'l message: Lena is waiting for you',
      'l message: -',
      'l message: Lena is waiting for you',
      'l message: -',
    ]);
  });

  test('a call that is over leaves a quiet notice', () async {
    group = state(help: help('1'));
    await pass(200);
    group = state();
    await pass(200);
    expect(told, [
      'l help: Lena needs help',
      'l help: -',
      'l helpOver: The call for help from Lena is over',
    ]);
  });

  test('who sits out hears calls for help only, and the meeting point later', () async {
    group = state(
      away: true,
      meet: at('Gratli'),
      help: help('1'),
      message: message('1', MessageKind.onBreak),
    );
    await pass(200);
    expect(told, ['l help: Lena needs help']);
    group = state(meet: at('Gratli'), help: help('1'));
    await pass(200);
    expect(told, ['l help: Lena needs help', 'Lena: meet at Gratli']);
  });

  test('an old message is not told after a time without reception', () async {
    group = state(message: message('1', MessageKind.waiting), help: help('1'));
    reception = false;
    await pass(1);
    clock = clock.add(const Duration(minutes: 40));
    reception = true;
    await pass(100);
    expect(told, ['l help: Lena needs help']);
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
          help: help('1'),
          message: message('1', MessageKind.waiting),
        ),
      ],
    );
    await pass(200);
    expect(told, isEmpty);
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
