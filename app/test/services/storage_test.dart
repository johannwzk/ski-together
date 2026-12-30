import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/analysis.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/session_store.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/map/map_repository.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'helpers.dart';

void main() {
  late Directory dir;
  late AppDb db;

  setUp(() {
    dir = tempDir();
    db = openDb('${dir.path}/ski.db');
  });

  group('settings', () {
    test('are kept, and unknown values fall back', () async {
      await DbSettingsStore(db).update(
        const AppSettings(name: 'Mia', units: Units.imperial, maxDifficulty: Difficulty.easy),
      );
      final read = readSettings(openDb(db.path));
      expect((read.name, read.units, read.maxDifficulty), ('Mia', Units.imperial, Difficulty.easy));
      db.putJson('settings', {'name': 'Mia', 'units': 'furlongs'});
      expect(readSettings(db).units, Units.metric);
    });

    test('remember what was asked and turned down', () async {
      expect(readSettings(db).pisteAsked, isFalse);
      await DbSettingsStore(db).update(
        const AppSettings(
          pisteAsked: true,
          skiTimesAsked: true,
          refused: {RecordingIssue.batteryOptimization},
        ),
      );
      final read = readSettings(openDb(db.path));
      expect(read.pisteAsked, isTrue);
      expect(read.skiTimesAsked, isTrue);
      expect(read.refused, {RecordingIssue.batteryOptimization});
      // From before there was the question: chosen in the settings, or not.
      db.putJson('settings', {'maxDifficulty': 'easy'});
      expect(readSettings(db).pisteAsked, isTrue);
      db.putJson('settings', {'maxDifficulty': 'advanced'});
      expect(readSettings(db).pisteAsked, isFalse);
    });
  });

  group('session store', () {
    DbSessionStore store(MockClient client) => DbSessionStore(
      db: db,
      analyzer: SessionAnalyzer(
        db: db,
        maps: MapRepository(dir: '${dir.path}/map', client: client),
      ),
    );

    test('computes totals without network and again once there is map data', () async {
      final day = skiRun(600);
      db.addFinishedSessions('Day', [day]);
      final offline = store(MockClient((_) => throw const SocketException('offline')));
      await offline.refresh();
      final summary = offline.sessions.value.single;
      expect(summary.stats.runCount, 1);
      expect(summary.areaName, isNull);
      expect(db.finishedSessions().single.detection, -detectionVersion);

      final online = store(MockClient((_) async => http.Response('', 404)));
      await online.refresh();
      expect(db.finishedSessions().single.detection, detectionVersion);

      final detail = await online.load(summary.id);
      expect(detail!.points.length, day.length);
      expect(detail.segments.where((s) => s.kind == SegmentKind.run).length, 1);

      await online.rename(summary.id, 'Powder');
      expect(online.sessions.value.single.name, 'Powder');
      await online.delete(summary.id);
      expect(online.sessions.value, isEmpty);
    });
  });

  group('map repository', () {
    MapRepository repository(MockClient client, {DateTime Function()? now}) => MapRepository(
      dir: '${dir.path}/map',
      client: client,
      base: Uri.parse('https://example.org/data/'),
      now: now ?? DateTime.now,
    );

    test('fetches once, keeps it without reception, and refreshes after a week', () async {
      final asked = <String>[];
      final ok = MockClient((r) async {
        asked.add(r.url.path);
        return http.Response('{"v":1}', 200);
      });
      expect(await repository(ok).refresh(['10_20']), isTrue);
      expect(asked, ['/data/cells/10_20.json']);
      expect(await repository(ok).refresh(['10_20']), isFalse);
      expect(asked.length, 1);

      final offline = MockClient((_) => throw const SocketException('offline'));
      DateTime later() => DateTime.now().add(const Duration(days: 8));
      await expectLater(
        repository(offline, now: later).refresh(['10_20']),
        throwsA(isA<MapOffline>()),
      );
      expect(repository(offline).hasAll(['10_20']), isTrue);
    });

    test('a login page does not replace the data', () async {
      final good = MockClient((_) async => http.Response('{"v":1}', 200));
      await repository(good).refresh(['1_1']);
      final hotel = MockClient((_) async => http.Response('<html>Welcome', 200));
      final r = repository(hotel, now: () => DateTime.now().add(const Duration(days: 8)));
      await expectLater(r.refresh(['1_1']), throwsA(isA<MapOffline>()));
      expect(File(r.pathsOf(['1_1']).single).readAsStringSync(), '{"v":1}');
    });
  });

  test('a database of the first version is brought up to date, with its sessions', () {
    final path = '${dir.path}/old.db';
    AppDb.open(path)
      ..createSession(name: 'Old day', start: t0)
      ..close();
    sqlite3.open(path)
      ..execute('ALTER TABLE sessions DROP COLUMN paces; PRAGMA user_version = 1;')
      ..close();
    for (var i = 0; i < 2; i++) {
      final old = openDb(path);
      expect(old.openSession()!.name, 'Old day');
      expect(old.recentRunPaces(), isEmpty);
    }
  });

  test('the pace is learned from the runs on known pistes', () async {
    final day = skiRun(600);
    final map = SkiMap(
      areas: const [],
      lifts: const [],
      pistes: [
        Piste(
          id: 'p',
          difficulty: Difficulty.easy,
          line: [for (var i = 0; i < day.length; i += 60) day[i].geo],
        ),
      ],
    );
    final maps = MapRepository(
      dir: '${dir.path}/map',
      client: MockClient((_) => throw const SocketException('offline')),
    );
    for (final cell in cellsAlong(day)) {
      final file = File(maps.pathsOf([cell]).single);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode(encodeSkiMap(map)));
    }
    for (var d = 0; d < 3; d++) {
      db.addFinishedSessions('Day $d', [
        [
          for (final p in day)
            TrackPoint(
              time: p.time.add(Duration(days: d)),
              lat: p.lat,
              lon: p.lon,
              ele: p.ele,
              speed: p.speed,
              accuracy: p.accuracy,
            ),
        ],
      ]);
    }
    final sessions = DbSessionStore(
      db: db,
      analyzer: SessionAnalyzer(db: db, maps: maps),
    );
    expect(sessions.pace, 1);
    await sessions.refresh();
    expect(db.recentRunPaces().length, 3);
    expect(sessions.pace, greaterThan(1.05));

    // Each run knows the pistes it went over, without reading its points.
    final ids = [for (final s in sessions.sessions.value) s.id];
    final segments = await sessions.segmentsOf([...ids, '999']);
    expect(segments.keys, ids);
    final runs = segments[ids.first]!.where((s) => s.kind == SegmentKind.run);
    expect(runs.expand((r) => r.pistes).first.maxSpeed, greaterThan(0));
  });

  test('lift rides stay marked as sent when a session is computed again', () {
    final s = db.createSession(name: 'Day', start: t0);
    LiftRide ride(int minute) => LiftRide(
      liftId: 'l1',
      start: t0.add(Duration(minutes: minute)),
      seconds: 400,
    );
    db.setLiftRides(s.key, [ride(0)]);
    db.markLiftRidesSent(db.unsentLiftRides(t0));
    db.setLiftRides(s.key, [ride(0), ride(20)]);
    expect(db.unsentLiftRides(t0).map((r) => r.start), [ride(20).start]);
    expect(db.ownLiftSeconds(), {
      'l1': [400, 400],
    });
  });
}
