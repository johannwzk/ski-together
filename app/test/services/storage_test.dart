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

import 'helpers.dart';
import 'old_schema.dart';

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

    test('remember the simple mode', () async {
      expect(readSettings(db).simple, isFalse);
      await DbSettingsStore(db).update(AppSettings(hidden: ShownPart.simple));
      expect(readSettings(openDb(db.path)).simple, isTrue);
      expect((db.getJson('settings')! as Map)['simple'], isTrue, reason: 'for an app before 0.5.0');
      db.putJson('settings', {'simple': true});
      expect(readSettings(db).hidden, ShownPart.simple, reason: 'from an app before 0.5.0');
    });

    test('remember what is hidden, and percent', () async {
      await DbSettingsStore(db).update(
        const AppSettings(
          hidden: {ShownPart.speed, ShownPart.bests},
          slopeInPercent: true,
          joinShortBreaks: true,
        ),
      );
      final read = readSettings(openDb(db.path));
      expect(read.hidden, {ShownPart.speed, ShownPart.bests});
      expect((read.simple, read.slopeInPercent, read.joinShortBreaks), (false, true, true));
      db.putJson('settings', {
        'hidden': ['speed', 'of a later version', 3],
      });
      expect(readSettings(db).hidden, {ShownPart.speed});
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

    test('wait for heights that are not published yet, but not where there is no piste', () async {
      final day = skiRun(600);
      final cell = jsonEncode(
        encodeSkiMap(SkiMap(areas: const [], lifts: const [], pistes: const [])),
      );
      http.Response answer(http.Request r) =>
          r.url.path.contains('/cells/') ? http.Response(cell, 200) : http.Response('', 404);
      db.addFinishedSessions('Day', [day]);
      await store(MockClient((r) async => answer(r))).refresh();
      final waiting = db.finishedSessions().single.detection;
      expect(waiting, isNot(anyOf(detectionVersion, -detectionVersion)));

      // The next day they are there.
      final later = MapRepository(
        dir: '${dir.path}/map',
        now: () => DateTime.now().add(const Duration(days: 2)),
        client: MockClient((r) async {
          if (!r.url.path.contains('/heights/')) return answer(r);
          final grid = HeightGrid(r.url.pathSegments.last.split('.').first);
          return http.Response.bytes(gzip.encode(grid.encode()), 200);
        }),
      );
      await DbSessionStore(
        db: db,
        analyzer: SessionAnalyzer(db: db, maps: later),
      ).refresh();
      expect(db.finishedSessions().single.detection, detectionVersion);
    });

    test('take the steepness from the ground once its heights are there', () async {
      final day = skiRun(600);
      db.addFinishedSessions('Day', [day]);
      final offline = store(MockClient((_) => throw const SocketException('offline')));
      await offline.refresh();
      expect(offline.sessions.value.single.stats.maxSlopeDeg, closeTo(11, 1));

      // It falls by 35 m every 100 m to the south, whatever the phone said.
      final online = store(
        MockClient((r) async {
          if (!r.url.path.contains('/heights/')) return http.Response('', 404);
          final grid = HeightGrid(r.url.pathSegments.last.split('.').first);
          for (var row = 0; row <= HeightGrid.rows; row++) {
            final metres = 2500 - (45 - grid.latOf(row)) * 111195 * 0.35;
            for (var col = 0; col <= grid.cols; col++) {
              grid.set(row, col, metres);
            }
          }
          return http.Response.bytes(gzip.encode(grid.encode()), 200);
        }),
      );
      await online.refresh();
      final summary = online.sessions.value.single;
      expect(summary.stats.maxSlopeDeg, closeTo(19.3, 1));
      final detail = await online.load(summary.id);
      expect(detail!.heights.at(day[9].lat, day[9].lon), isNotNull);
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

    test('with part of it missing, what came is used and only the rest asked again', () async {
      final asked = <String>[];
      var reception = false;
      final maps = repository(
        MockClient((r) async {
          asked.add(r.url.path);
          if (r.url.path.endsWith('/1_2.json') && !reception) {
            throw const SocketException('offline');
          }
          // No pistes there.
          if (r.url.path.endsWith('/1_3.json')) return http.Response('', 404);
          return http.Response('{"v":1}', 200);
        }),
      );
      final cells = ['1_1', '1_2', '1_3'];
      expect(await maps.refresh(cells), isTrue);
      expect(maps.hasAll(cells), isFalse);
      expect(maps.hasAll(['1_1', '1_3']), isTrue);

      asked.clear();
      await expectLater(maps.refresh(cells), throwsA(isA<MapOffline>()));
      expect(asked, ['/data/cells/1_2.json']);

      reception = true;
      expect(await maps.refresh(cells), isTrue);
      expect(maps.hasAll(cells), isTrue);
    });

    test('a login page does not replace the data', () async {
      final good = MockClient((_) async => http.Response('{"v":1}', 200));
      await repository(good).refresh(['1_1']);
      final hotel = MockClient((_) async => http.Response('<html>Welcome', 200));
      final r = repository(hotel, now: () => DateTime.now().add(const Duration(days: 8)));
      await expectLater(r.refresh(['1_1']), throwsA(isA<MapOffline>()));
      expect(File(r.pathsOf(['1_1']).single).readAsStringSync(), '{"v":1}');
    });

    final noPistes = jsonEncode(
      encodeSkiMap(SkiMap(areas: const [], lifts: const [], pistes: const [])),
    );

    test('heights are fetched once, kept without reception and never stop anything', () async {
      final asked = <String>[];
      final grid = HeightGrid('10_20');
      for (var i = 0; i < 9; i++) {
        grid.set(4 + i ~/ 3, 4 + i % 3, 1234);
      }
      final client = MockClient((r) async {
        asked.add(r.url.path);
        return switch (r.url.path) {
          '/data/cells/10_20.json' => http.Response(noPistes, 200),
          '/data/heights/10_20.bin' => http.Response.bytes(gzip.encode(grid.encode()), 200),
          _ => http.Response('', 404),
        };
      });
      final maps = repository(client);
      await maps.refresh(['10_20', '11_20']);
      expect(maps.hasHeights(['10_20']), isFalse);
      asked.clear();
      expect(await maps.refreshHeights(['10_20', '11_20']), isTrue);
      expect(asked, ['/data/heights/10_20.bin', '/data/heights/11_20.bin']);
      expect(maps.hasHeights(['10_20', '11_20']), isTrue);
      expect(await maps.refreshHeights(['10_20', '11_20']), isFalse);
      expect(asked, hasLength(2));

      final read = await maps.heights(['10_20', '11_20']);
      expect(read.at(grid.latOf(5), grid.lonOf(5)), 1234);
      final map = await maps.cachedCells(['10_20']);
      expect(map.heights.at(grid.latOf(5), grid.lonOf(5)), 1234);

      // A year later: without reception, behind a login page, and no longer published.
      DateTime later() => DateTime.now().add(const Duration(days: 365));
      for (final client in [
        MockClient((_) => throw const SocketException('offline')),
        MockClient((_) async => http.Response('<html>Welcome', 200)),
        MockClient((_) async => http.Response('', 404)),
      ]) {
        final maps = repository(client, now: later);
        expect(await maps.refreshHeights(['10_20']), isFalse);
        expect((await maps.heights(['10_20'])).isEmpty, isFalse);
      }
    });

    test('damaged heights do not hide the map', () async {
      final maps = repository(
        MockClient(
          (r) async => r.url.path.endsWith('.bin')
              ? http.Response.bytes(gzip.encode([9, 9, 9]), 200)
              : http.Response(noPistes, 200),
        ),
      );
      await maps.refresh(['10_20']);
      await maps.refreshHeights(['10_20']);
      expect((await maps.cachedCells(['10_20'])).heights.at(1.05, 2.05), isNull);
    });
  });

  // Version 1 is 0.1.0 and 0.2.0, version 2 is 0.2.1 and 0.3.0.
  for (final version in [1, 2]) {
    test('a database of version $version is brought up to date and loses nothing', () {
      final path = '${dir.path}/old.db';
      writeOldDb(path, version: version, running: true);
      for (var i = 0; i < 2; i++) {
        final now = openDb(path);
        expect(
          [for (final s in now.finishedSessions()) (s.name, s.imported, s.edited, s.note)],
          [('From a file', true, false, ''), ('Old day', false, false, '')],
        );
        for (final row in [...now.finishedSessions(), now.openSession()!]) {
          expect(now.points(row.key).length, 60, reason: row.name);
          expect(now.points(row.key).last.speed, 8.5);
        }
        expect(now.openSession()!.name, 'Today');
        expect(readSettings(now).name, 'Mia');
        expect(now.recentRunPaces(), isEmpty);
        expect(now.photoIds(), isEmpty);
      }
      // The recording goes on after the update.
      final now = openDb(path);
      final today = now.openSession()!;
      now
        ..addPoints(today.key, 60, [
          for (final p in skiRun(10))
            TrackPoint(time: today.start.add(Duration(minutes: 2)), lat: p.lat, lon: p.lon),
        ])
        ..finishSession(today.key);
      expect(now.points(today.key).length, 70);
      expect(now.finishedSessions(), hasLength(3));
    });
  }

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

  test('short breaks count as skiing for as long as that is switched on', () async {
    final run = skiRun(400);
    final end = run.last;
    TrackPoint later(int s, {double up = 0, double speed = 0}) => TrackPoint(
      time: end.time.add(Duration(seconds: s)),
      lat: end.lat + up * 3 / 111195,
      lon: end.lon,
      ele: end.ele! + up,
      speed: speed,
      accuracy: 4,
    );
    db.addFinishedSessions('Day', [
      [
        ...run,
        for (var s = 1; s <= 180; s++) later(s),
        for (var s = 1; s <= 300; s++) later(180 + s, up: 1.3 * s, speed: 4.1),
      ],
    ]);
    final settings = DbSettingsStore(db);
    final sessions = DbSessionStore(
      db: db,
      analyzer: SessionAnalyzer(
        db: db,
        maps: MapRepository(
          dir: '${dir.path}/map',
          client: MockClient((_) => throw const SocketException('offline')),
        ),
      ),
      settings: settings.settings,
    );
    await sessions.refresh();
    final id = sessions.sessions.value.single.id;
    Duration skiing() => sessions.sessions.value.single.stats.skiTime;
    Future<List<String>> kinds() async => [
      for (final s in (await sessions.load(id))!.segments) s.kind.name,
    ];

    final moving = skiing();
    expect(await kinds(), ['run', 'rest', 'lift']);
    await settings.update(const AppSettings(joinShortBreaks: true));
    expect(await kinds(), ['run', 'lift']);
    expect(skiing() - moving, greaterThan(const Duration(minutes: 2)));
    await settings.update(const AppSettings());
    expect(await kinds(), ['run', 'rest', 'lift']);
    expect(skiing(), moving);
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
