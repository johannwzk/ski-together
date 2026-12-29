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
  ServerProcess(this.dir);

  final Directory dir;
  int port = 0;
  Process? _process;

  Future<void> compile() async {
    // Not bin/dart, which would wait for the running `flutter test`.
    final dart = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
    final built = await Process.run(dart, [
      ...['compile', 'exe', '--packages=.dart_tool/package_config.json'],
      ...['../server/bin/server.dart', '-o', '${dir.path}/server'],
    ]);
    if (built.exitCode != 0) fail('${built.stdout}${built.stderr}');
  }

  Future<void> start() async {
    final process = _process = await Process.start(
      '${dir.path}/server',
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
  test('a day of two friends with the real server', () async {
    final dir = tempDir();
    final server = ServerProcess(dir);
    await server.compile();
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

    // The server loses power while both ski on, and is back a while later.
    await server.stop(ProcessSignal.sigkill);
    await anna.sees((v) => v.link == GroupLink.offline);
    expect(anna.view.group!.members.length, 2, reason: 'the last state stays visible');
    final before = ben.stored;
    await Future.wait([anna.ski(200), ben.ski(200)]);
    expect(ben.stored, greaterThanOrEqualTo(before + 190), reason: 'recording goes on');
    await server.start();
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
}
