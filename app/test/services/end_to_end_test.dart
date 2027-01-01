import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/group/group_client.dart';
import 'package:skitogether/recording/position_sharer.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

/// The server as people run it: compiled, in its own process.
class ServerProcess {
  ServerProcess(this.exe, this.dir);

  final String exe;
  final Directory dir;
  int port = 0;
  Process? _process;

  static Future<void> compile(String exe) async {
    // Not bin/dart, which would wait for the running `flutter test`.
    final dart = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
    final built = await Process.run(dart, [
      ...['compile', 'exe', '--packages=.dart_tool/package_config.json'],
      ...['../server/bin/server.dart', '-o', exe],
    ]);
    if (built.exitCode != 0) fail('${built.stdout}${built.stderr}');
  }

  Future<void> start() async {
    final process = _process = await Process.start(
      exe,
      const [],
      environment: {
        'SKI_PORT': '$port',
        'SKI_DATA_DIR': '${dir.path}/data',
        'SKI_CREATE_CODE': 'secret',
      },
    );
    unawaited(stderr.addStream(process.stderr));
    final ready = await process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 10));
    port = int.parse(RegExp(r':(\d+),').firstMatch(ready)![1]!);
  }

  Future<void> stop([ProcessSignal signal = ProcessSignal.sigterm]) async {
    final process = _process;
    _process = null;
    process?.kill(signal);
    await process?.exitCode;
  }
}

/// Everything a phone does for a group: screens' side, recorder, sharing.
class Phone {
  Phone._(this.db, this.group, this.recorder, this.sharer, this._gps);

  static Future<Phone> start(Directory dir, String name, http.Client client) async {
    final db = openDb('${dir.path}/$name.db');
    final settings = DbSettingsStore(db);
    await settings.update(AppSettings(name: name));
    final gps = FakeGps();
    late final PositionSharer sharer;
    final group = GroupClient(
      db: db,
      settings: settings.settings,
      client: client,
      onChanged: () => sharer.reload(),
    );
    late final Phone phone;
    final recorder = Recorder(db: db, source: gps, now: () => phone.clock);
    sharer = PositionSharer(db: db, recorder: recorder, client: client);
    phone = Phone._(db, group, recorder, sharer, gps);
    db.createSession(name: 'Day', start: phone.clock);
    recorder.sync();
    group.setForeground(true);
    addTearDown(group.dispose);
    return phone;
  }

  final AppDb db;
  final GroupClient group;
  final Recorder recorder;
  final PositionSharer sharer;
  final FakeGps _gps;

  /// Runs ahead in fast motion, but never past the real time: the server does not
  /// believe positions from the future.
  var clock = DateTime.now().toUtc().subtract(const Duration(hours: 1));
  double lat = 47;

  GroupView get view => group.view.value;
  Future<void> sees(bool Function(GroupView) wanted) => until(group.view, wanted);

  /// Skis on for so many seconds, in fast motion.
  Future<void> ski(int seconds) async {
    for (var i = 0; i < seconds; i++) {
      clock = clock.add(const Duration(seconds: 1));
      lat += 1e-5;
      _gps.emit(TrackPoint(time: clock, lat: lat, lon: 10, speed: 8, accuracy: 5));
      recorder.tick();
      sharer.tick();
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  int get stored => db.points(recorder.session!.key).length;
}

void main() {
  late final String exe;
  // Also run against a published server (before-release.yml).
  final given = Platform.environment['SKI_SERVER'];
  setUpAll(() async {
    exe = given ?? '${tempDir().path}/server';
    if (given == null) await ServerProcess.compile(exe);
  });

  test('a day of two friends with the real server', () async {
    final dir = tempDir();
    final server = ServerProcess(exe, dir);
    await server.start();
    addTearDown(server.stop);
    final client = http.Client();
    addTearDown(client.close);
    final anna = await Phone.start(dir, 'Anna', client);
    final ben = await Phone.start(dir, 'Ben', client);

    LivePosition? positionOf(Phone who, GroupView v) =>
        v.group?.members.where((m) => m.id == who.view.myId).firstOrNull?.position;

    // Create and join.
    await anna.group.create(
      server: Uri.parse('http://127.0.0.1:${server.port}'),
      groupName: 'Crew',
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 8)),
      createCode: 'secret',
    );
    await ben.group.join(anna.group.invite!);
    await ben.sees((v) => v.link == GroupLink.online);
    await anna.sees((v) => v.link == GroupLink.online && v.others.length == 1);
    final benId = ben.view.myId!;

    // Positions go both ways.
    await Future.wait([anna.ski(12), ben.ski(12)]);
    await anna.sees((v) => positionOf(ben, v) != null);
    await ben.sees((v) => positionOf(anna, v) != null);

    // Hiding removes the position at once, and nothing new arrives.
    await ben.group.setSharingPaused(true);
    await anna.sees((v) => v.others.single.paused && positionOf(ben, v) == null);
    await ben.ski(30);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(positionOf(ben, anna.view), isNull);
    await ben.group.setSharingPaused(false);
    await ben.ski(12);
    await anna.sees((v) => positionOf(ben, v) != null);

    // Meet, admins, route.
    await ben.group.setMeet(const GeoPoint(47, 10), 'Hut');
    await anna.sees((v) => v.group!.meet?.label == 'Hut');
    await anna.group.setAdmin(benId, true);
    await ben.sees((v) => v.me!.admin);
    await ben.group.setRoute('Tour', const [RouteStop(lat: 47, lon: 10, label: 'Hut')]);
    await anna.sees((v) => v.group!.route?.name == 'Tour');

    // For some of the group only. A server up to 0.4.1 would give it to everybody, so it must
    // not even get it.
    final forSome = ben.view.group!.routesForSome;
    if (given == null) expect(forSome, isTrue);
    const mine = [RouteStop(lat: 47, lon: 10, label: 'Lift')];
    final shared = ben.group.setRoute('Only mine', mine, people: {benId});
    if (forSome) {
      await shared;
      await ben.sees((v) => v.group!.route?.name == 'Only mine');
      expect(ben.view.group!.route!.people, {benId});
    } else {
      await expectLater(
        shared,
        throwsA(isA<GroupException>().having((e) => e.code, 'code', 'incompatible')),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(anna.view.group!.route!.name, 'Tour');
    if (forSome) await ben.group.clearRoute();
    await ben.sees((v) => v.group!.route?.name == 'Tour' && v.group!.route!.people == null);

    // Messages; servers up to 0.3.0 do not know them, and everything else works.
    final canMessage = ben.view.group!.canMessage;
    if (given == null) expect(canMessage, isTrue);
    if (canMessage) {
      await ben.group.sendMessage(MessageKind.waiting);
      await anna.sees((v) => v.others.single.message?.kind == MessageKind.waiting);
    }

    // The server loses power while both ski on, and is back a while later.
    await server.stop(ProcessSignal.sigkill);
    await anna.sees((v) => v.link == GroupLink.offline);
    expect(anna.view.group!.members.length, 2, reason: 'the last state stays visible');
    final before = ben.stored;
    await Future.wait([anna.ski(200), ben.ski(200)]);
    expect(ben.stored, greaterThanOrEqualTo(before + 190), reason: 'recording goes on');
    if (canMessage) {
      await ben.group.callForHelp(const GeoPoint(47, 10), accuracy: 8);
      expect(ben.group.myHelp.value!.sentAt, isNull);
    }
    await server.start();
    if (canMessage) {
      await anna.sees((v) => v.others.single.help?.place == const GeoPoint(47, 10));
      expect(ben.group.myHelp.value!.sentAt, isNotNull);
      await ben.group.endHelp();
      await anna.sees((v) => v.others.single.help == null);
    }
    await anna.sees((v) => v.link == GroupLink.online);
    await ben.sees((v) => v.link == GroupLink.online);
    expect(anna.view.group!.route?.name, 'Tour');
    expect(anna.view.group!.meet?.label, 'Hut');
    expect(anna.view.others.single.admin, isTrue);
    final back = ben.clock;
    await ben.ski(130);
    await anna.sees((v) => positionOf(ben, v)?.time.isAfter(back) ?? false);

    // Removed: the old invite is worthless, sharing ends, recording does not.
    final oldInvite = anna.group.invite!;
    await anna.group.removeMember(benId);
    await ben.sees((v) => v.link == GroupLink.none && v.lostGroup == 'Crew');
    final atRemoval = ben.stored;
    await ben.ski(30);
    expect(ben.stored, greaterThanOrEqualTo(atRemoval + 25));
    expect(ben.recorder.status, RecorderStatus.recording);
    await expectLater(
      ben.group.join(oldInvite),
      throwsA(isA<GroupException>().having((e) => e.code, 'code', 'not_found')),
    );
    expect(anna.view.others, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('admins look after a group on the real server', () async {
    final dir = tempDir();
    final server = ServerProcess(exe, dir);
    await server.start();
    addTearDown(server.stop);
    final client = http.Client();
    addTearDown(client.close);
    final anna = await Phone.start(dir, 'Anna', client);
    final ben = await Phone.start(dir, 'Ben', client);
    Matcher fails(String code) =>
        throwsA(isA<GroupException>().having((e) => e.code, 'code', code));

    final firstEnd = DateTime.now().toUtc().add(const Duration(seconds: 4));
    await anna.group.create(
      server: Uri.parse('http://127.0.0.1:${server.port}'),
      groupName: 'Crew',
      expiresAt: firstEnd,
      createCode: 'secret',
    );
    await ben.group.join(anna.group.invite!);
    await ben.sees((v) => v.link == GroupLink.online);
    final annaId = anna.view.myId!, benId = ben.view.myId!;

    // Renamed and extended, it outlives the end first set.
    final end = DateTime.now().toUtc().add(const Duration(hours: 8));
    await anna.group.updateGroup(name: 'Powder', expiresAt: end);
    expect(anna.view.group!.name, 'Powder', reason: 'no need to wait for the WebSocket');
    await ben.sees((v) => v.group!.name == 'Powder');
    expect(ben.view.group!.expiresAt.millisecondsSinceEpoch, end.millisecondsSinceEpoch);
    await expectLater(
      anna.group.updateGroup(expiresAt: end.add(const Duration(days: 30))),
      fails('bad_request'),
    );

    // What only admins may do, and being one for a while.
    const stops = [RouteStop(lat: 47, lon: 10, label: 'Hut')];
    for (final forbidden in [
      () => ben.group.updateGroup(name: 'Mine'),
      () => ben.group.setAdmin(benId, true),
      () => ben.group.setMemberAway(annaId, true),
      () => ben.group.removeMember(annaId),
      () => ben.group.setRoute('Tour', stops),
      () => ben.group.clearRoute(),
      () => ben.group.endGroup(),
    ]) {
      await expectLater(forbidden(), fails('not_admin'));
    }
    await expectLater(anna.group.setAdmin(annaId, false), fails('bad_request'));
    await anna.group.setAdmin(benId, true);
    await ben.sees((v) => v.me!.admin);
    await ben.group.setRoute('Tour', stops, startAt: end.subtract(const Duration(hours: 7)));
    await anna.sees((v) => v.group!.route?.startAt != null);
    await anna.group.clearRoute();
    await ben.sees((v) => v.group!.route == null);
    await anna.group.setAdmin(benId, false);
    await ben.sees((v) => !v.me!.admin);
    await expectLater(ben.group.setRoute('Tour', stops), fails('not_admin'));

    // Meeting at a time; everyone may set and clear it.
    final at = DateTime.now().toUtc().add(const Duration(hours: 1));
    await ben.group.setMeet(const GeoPoint(47, 10), 'Hut', at: at);
    await anna.sees((v) => v.group!.meet?.at != null);
    expect(anna.view.group!.meet!.at!.millisecondsSinceEpoch, at.millisecondsSinceEpoch);
    await anna.group.clearMeet();
    await ben.sees((v) => v.group!.meet == null);

    await Future<void>.delayed(firstEnd.difference(DateTime.now()) + const Duration(seconds: 1));
    await ben.group.setAway(true);
    await anna.sees((v) => v.others.single.away);

    // Over for everyone, also for a phone that is out of reach at that moment.
    ben.group.setForeground(false);
    final invite = anna.group.invite!;
    await anna.group.endGroup();
    expect(anna.view.inGroup, isFalse);
    expect(anna.view.lostGroup, isNull);
    ben.group.setForeground(true);
    await ben.sees((v) => !v.inGroup && v.lostGroup == 'Powder');
    await expectLater(ben.group.join(invite), fails('not_found'));
  }, timeout: const Timeout(Duration(minutes: 1)));
}
