import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/server.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/group/group_api.dart';
import 'package:skitogether/group/group_client.dart';
import 'package:skitogether/group/membership.dart';
import 'package:skitogether/recording/position_sharer.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

/// Runs against the real server from server/.
void main() {
  late Directory dir;
  late SkiServer server;
  final client = http.Client();

  setUp(() async {
    dir = tempDir();
    server = SkiServer(ServerConfig(port: 0, dataDir: '${dir.path}/server', createCode: 'secret'));
    await server.start();
    addTearDown(() => server.stop());
  });

  Uri address() => Uri.parse('http://127.0.0.1:${server.port}');
  DateTime tonight() => DateTime.now().toUtc().add(const Duration(hours: 8));

  Future<(GroupClient, AppDb, DbSettingsStore)> phone(String name, {ToldNotices? notices}) async {
    final db = openDb('${dir.path}/$name.db');
    final settings = DbSettingsStore(db);
    await settings.update(AppSettings(name: name));
    final group = GroupClient(db: db, settings: settings.settings, client: client, notices: notices)
      ..setForeground(true);
    addTearDown(group.dispose);
    return (group, db, settings);
  }

  Future<void> create(GroupClient c) =>
      c.create(server: address(), groupName: 'Crew', expiresAt: tonight(), createCode: 'secret');

  test('messages and calls for help reach the others', () async {
    final (anna, _, _) = await phone('Anna');
    await create(anna);
    final (ben, _, _) = await phone('Ben');
    await ben.join(anna.invite!);
    Member seen(GroupView v) => v.group!.members.last;

    await ben.sendMessage(MessageKind.comeToMe, where: const GeoPoint(47, 10));
    await until(anna.view, (v) => seen(v).message?.place == const GeoPoint(47, 10));
    await ben.clearMessage();
    await until(anna.view, (v) => seen(v).message == null);

    await ben.callForHelp(const GeoPoint(47, 10.1), accuracy: 8);
    expect(ben.myHelp.value!.sentAt, isNotNull);
    await until(anna.view, (v) => seen(v).help?.accuracy == 8);
    await ben.endHelp();
    expect(ben.myHelp.value, isNull);
    await until(anna.view, (v) => seen(v).help == null);

    anna.openLink(Uri.parse('skitogether://help'));
    expect(anna.showHelp.value, isTrue);
    anna.openLink(Uri.parse('skitogether://member/${ben.view.value.myId}'));
    expect(anna.showMember.value, ben.view.value.myId);
  });

  test('a tapped notice finds what only the recorder has heard so far', () async {
    final (anna, db, _) = await phone('Anna');
    await create(anna);
    await until(anna.view, (v) => v.link == GroupLink.online);
    anna.setForeground(false);
    final m = StoredMembership.read(db)!;
    final meet = MeetPoint(
      lat: 47,
      lon: 10,
      label: 'Gratli',
      byMemberId: 'ben',
      setAt: DateTime.now().toUtc(),
    );
    StoredMembership.update(db, m.token, (m) => m.copyWith(group: m.group.withMeet(meet)));

    // Android hands over the link before it says that the app is in front.
    String? found;
    anna.showMeet.addListener(() => found = anna.view.value.group!.meet?.label);
    anna.openLink(Uri.parse('skitogether://meet'));
    expect(found, 'Gratli');
  });

  test('with the app open a call for help is told always, the rest unless it is in view', () async {
    final notices = ToldNotices();
    final (anna, _, _) = await phone('Anna', notices: notices);
    await create(anna);
    final (ben, _, _) = await phone('Ben');
    await ben.join(anna.invite!);
    await until(anna.view, (v) => v.link == GroupLink.online && v.group!.members.length == 2);
    final b = ben.view.value.myId!;
    Member seen(GroupView v) => v.group!.members.last;
    notices.told.clear();

    await ben.setMeet(const GeoPoint(47, 10), 'Gratli');
    await until(anna.view, (v) => v.group!.meet != null);
    await ben.sendMessage(MessageKind.waiting);
    await until(anna.view, (v) => seen(v).message != null);
    // What I do myself is no news, also when the server tells me of it.
    await anna.setMeet(const GeoPoint(47, 10.1), 'Medrig');
    await anna.clearMeet();
    await until(ben.view, (v) => v.group!.meet == null);
    await ben.clearMessage();
    await until(anna.view, (v) => seen(v).message == null);
    // The server may tell of both at once.
    expect(notices.told.toSet(), {
      'Ben: meet at Gratli',
      '$b message: Ben is waiting for you',
      '-',
      '$b message: -',
    });

    notices.told.clear();
    anna.watched.value = true;
    await ben.setMeet(const GeoPoint(47, 10), 'Gratli');
    await ben.sendMessage(MessageKind.onBreak);
    await ben.callForHelp(const GeoPoint(47, 10));
    await until(anna.view, (v) => seen(v).help != null);
    expect(notices.told, ['$b help: Ben needs help']);
  });

  test('a call for help has its place again after a restart of the server', () async {
    final (anna, _, _) = await phone('Anna');
    await create(anna);
    final (ben, benDb, _) = await phone('Ben');
    await ben.join(anna.invite!);
    await ben.callForHelp(const GeoPoint(47, 10), accuracy: 8);
    // As if it had been sent a while ago.
    final stored = (benDb.getJson('help')! as Map).cast<String, Object?>();
    benDb.putJson('help', {...stored, 'sentAt': (stored['sentAt']! as int) - 120000});
    await until(anna.view, (v) => v.group!.members.last.help != null);
    final port = server.port;
    await server.stop();
    await until(anna.view, (v) => v.link == GroupLink.offline);
    server = SkiServer(
      ServerConfig(port: port, dataDir: '${dir.path}/server', createCode: 'secret'),
    );
    await server.start();
    await until(
      anna.view,
      (v) =>
          v.link == GroupLink.online && v.group!.members.last.help?.place == const GeoPoint(47, 10),
    );
  });

  test('who is removed with a call for help out hears of it', () async {
    final (anna, _, _) = await phone('Anna');
    await create(anna);
    final notices = ToldNotices();
    final (ben, _, _) = await phone('Ben', notices: notices);
    await ben.join(anna.invite!);
    await until(ben.view, (v) => v.link == GroupLink.online);
    await ben.callForHelp(const GeoPoint(47, 10));
    await anna.removeMember(ben.view.value.myId!);
    await until(ben.view, (v) => v.link == GroupLink.none);
    expect(notices.told.last, 'me helpLost: Your friends no longer see your call for help');
    expect(ben.myHelp.value!.lost, isTrue);

    await ben.join(anna.invite!);
    expect(ben.myHelp.value, isNull);
    expect(notices.told.last, 'me helpLost: -');
    await ben.callForHelp(const GeoPoint(47, 10));
    await ben.leave();
    expect(ben.myHelp.value, isNull);
    expect(notices.told.last, 'me helpLost: -');
  });

  test('create, invite, join, meet, settings, leave', () async {
    final (anna, annaDb, settings) = await phone('Anna');
    expect((await anna.serverInfo(address())).createCodeRequired, isTrue);
    await expectLater(
      anna.create(server: address(), groupName: 'Crew', expiresAt: tonight(), createCode: 'no'),
      fails('wrong_create_code'),
    );
    await create(anna);
    await until(anna.view, (v) => v.link == GroupLink.online);

    final (ben, _, _) = await phone('Ben');
    ben.openLink(anna.invite!.appLink);
    final invite = ben.pendingInvite.value!;
    expect((await ben.preview(invite)).groupName, 'Crew');
    await ben.join(invite);
    await until(anna.view, (v) => v.group!.members.length == 2);

    await ben.setMeet(const GeoPoint(47, 10), 'Hut');
    await until(anna.view, (v) => v.group!.meet?.label == 'Hut');
    await settings.update(settings.settings.value.copyWith(name: 'Anna B'));
    await until(ben.view, (v) => v.group!.members.any((m) => m.name == 'Anna B'));

    // The create code must not be kept anywhere on the phone.
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.contains('Anna'))) {
      expect(String.fromCharCodes(f.readAsBytesSync()), isNot(contains('secret')));
    }

    await ben.leave();
    expect(ben.view.value.link, GroupLink.none);
    await until(anna.view, (v) => v.group!.members.length == 1);
    expect(StoredMembership.read(annaDb)!.group.members.length, 1);
  });

  test('admins manage the group and its route', () async {
    final (anna, _, _) = await phone('Anna');
    await create(anna);
    final (ben, _, _) = await phone('Ben');
    await ben.join(anna.invite!);
    await until(ben.view, (v) => v.link == GroupLink.online);
    final benId = ben.view.value.myId!;
    await expectLater(ben.updateGroup(name: 'Mine'), fails('not_admin'));

    await anna.setAdmin(benId, true);
    await until(ben.view, (v) => v.me!.admin);
    await ben.updateGroup(name: 'Ours');
    final startAt = DateTime.now().add(const Duration(hours: 1));
    await ben.setRoute('Tour', const [
      RouteStop(lat: 47, lon: 10, label: 'Hut'),
      RouteStop(lat: 47.01, lon: 10, label: 'Lift', featureId: 'w1'),
    ], startAt: startAt);
    await until(anna.view, (v) => v.group!.name == 'Ours' && v.group!.route?.stops.length == 2);
    expect(anna.view.value.group!.route!.stops.last.featureId, 'w1');
    expect(
      anna.view.value.group!.route!.startAt!.millisecondsSinceEpoch,
      startAt.millisecondsSinceEpoch,
    );
    await anna.clearRoute();
    await until(ben.view, (v) => v.group!.route == null);

    final before = anna.invite!;
    await anna.removeMember(benId);
    await until(ben.view, (v) => v.link == GroupLink.none);
    expect(ben.view.value.lostGroup, 'Ours');
    expect(anna.invite!.code, isNot(before.code));
    await expectLater(ben.join(before), fails('not_found'));
    await ben.join(anna.invite!);
    expect(ben.view.value.lostGroup, isNull);

    await until(ben.view, (v) => v.link == GroupLink.online);
    await anna.endGroup();
    expect(anna.view.value.lostGroup, isNull, reason: 'Anna ended it herself');
    await until(ben.view, (v) => v.lostGroup == 'Ours');
  });

  test('sits out for a while, by oneself or set by an admin', () async {
    final (anna, _, _) = await phone('Anna');
    await create(anna);
    final (ben, _, _) = await phone('Ben');
    await ben.join(anna.invite!);
    await until(ben.view, (v) => v.link == GroupLink.online);
    await expectLater(ben.setMemberAway(anna.view.value.myId!, true), fails('not_admin'));

    await anna.setMemberAway(ben.view.value.myId!, true);
    await until(ben.view, (v) => v.me!.away);
    await ben.setAway(false);
    expect(ben.view.value.me!.away, isFalse);
    await ben.setAway(true);
    await until(anna.view, (v) => v.group!.members.any((m) => m.name == 'Ben' && m.away));
  });

  test('shows the last state without reception and comes back by itself', () async {
    final (anna, db, settings) = await phone('Anna');
    await create(anna);
    await until(anna.view, (v) => v.link == GroupLink.online);
    final port = server.port;
    await server.stop();
    await until(anna.view, (v) => v.link == GroupLink.offline);
    expect(anna.view.value.group!.name, 'Crew');
    await anna.setSharingPaused(true);
    expect(StoredMembership.read(db)!.sharingPaused, isTrue);

    // A fresh start of the app without reception still knows the group.
    final again = GroupClient(db: db, settings: settings.settings, client: client);
    expect(again.view.value.group!.name, 'Crew');
    again.dispose();

    server = SkiServer(
      ServerConfig(port: port, dataDir: '${dir.path}/server', createCode: 'secret'),
    );
    await server.start();
    await until(anna.view, (v) => v.link == GroupLink.online);
    // What was changed offline has reached the server.
    await until(anna.view, (v) => v.me!.paused);
  });

  test('a request without an answer does not keep its connection', () async {
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(silent.close);
    final closed = silent.first.then((s) => s.drain<void>().catchError((_) {}));
    final api = GroupApi(
      Uri.parse('http://127.0.0.1:${silent.port}'),
      client: client,
      patience: const Duration(milliseconds: 300),
    );
    await expectLater(api.info(), fails('offline'));
    await closed.timeout(const Duration(seconds: 2));
  });

  test('leaving without reception is made up for later', () async {
    final (anna, _, _) = await phone('Anna');
    await create(anna);
    final (ben, _, _) = await phone('Ben');
    await ben.join(anna.invite!);
    final port = server.port;
    await server.stop();
    await ben.leave();
    expect(ben.view.value.link, GroupLink.none);
    server = SkiServer(
      ServerConfig(port: port, dataDir: '${dir.path}/server', createCode: 'secret'),
    );
    await server.start();
    ben
      ..setForeground(false)
      ..setForeground(true);
    await until(anna.view, (v) => v.link == GroupLink.online && v.group!.members.length == 1);
  });

  test('a group extended while a phone had no reception is not lost', () async {
    final (anna, db, settings) = await phone('Anna');
    await create(anna);
    // What the phone still knows says that the group is over.
    final m = StoredMembership.read(db)!;
    StoredMembership.setExpiry(db, m.token, t0);
    final later = GroupClient(db: db, settings: settings.settings, client: client);
    addTearDown(later.dispose);
    expect(later.view.value.link, GroupLink.offline);
    later.setForeground(true);
    await until(later.view, (v) => v.link == GroupLink.online);
    expect(later.view.value.group!.expiresAt, m.group.expiresAt);
  });

  test('a group that is over is dropped once the server says so', () async {
    final (anna, db, _) = await phone('Anna');
    await create(anna);
    await until(anna.view, (v) => v.link == GroupLink.online);
    anna.setForeground(false);
    final port = server.port;
    await server.stop();
    // The server forgets groups that ended while it was off.
    final file = File('${dir.path}/server/groups.json');
    expect(file.existsSync(), isTrue);
    file.deleteSync();
    server = SkiServer(
      ServerConfig(port: port, dataDir: '${dir.path}/server', createCode: 'secret'),
    );
    await server.start();
    anna.setForeground(true);
    await until(anna.view, (v) => v.link == GroupLink.none);
    expect(anna.view.value.lostGroup, 'Crew');
    expect(StoredMembership.read(db), isNull);
  });

  test('http is refused for servers on the internet', () async {
    expect(isPrivateHost('192.168.1.5'), isTrue);
    expect(isPrivateHost('172.32.0.1'), isFalse);
    final (anna, _, _) = await phone('Anna');
    await expectLater(anna.serverInfo(Uri.parse('http://example.org')), fails('bad_request'));
  });

  test('the recorder shares positions, but none while paused', () async {
    final (anna, db, _) = await phone('Anna');
    await create(anna);
    await until(anna.view, (v) => v.link == GroupLink.online);

    var clock = DateTime.now().toUtc();
    final gps = FakeGps();
    final recorder = Recorder(db: db, source: gps, now: () => clock);
    final sharer = PositionSharer(
      db: db,
      recorder: recorder,
      client: client,
      battery: () async => 77,
    );
    db.createSession(name: 'Day', start: clock);
    recorder.sync();

    Future<void> pass(int seconds) async {
      for (var i = 0; i < seconds; i++) {
        clock = clock.add(const Duration(seconds: 1));
        gps.emit(TrackPoint(time: clock, lat: 47 + i / 1e5, lon: 10, speed: 8, accuracy: 5));
        recorder.tick();
        sharer.tick();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    await pass(15);
    await until(anna.view, (v) => v.me?.position != null);
    expect(anna.view.value.me!.position!.battery, 77);
    expect(anna.view.value.me!.position!.pace, 1);

    await anna.setSharingPaused(true);
    sharer.reload();
    await pass(15);
    await until(anna.view, (v) => v.me!.position == null);

    await anna.setSharingPaused(false);
    sharer.reload();
    await pass(15);
    await until(anna.view, (v) => v.me!.position != null);
  });
}
