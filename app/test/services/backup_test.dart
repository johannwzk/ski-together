import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/backup.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/gpx_import.dart';
import 'package:skitogether/data/route_store.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/group/membership.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'helpers.dart';
import 'import_test.dart' show way;
import 'old_schema.dart';

void main() {
  late Directory dir;
  late AppDb old, fresh;
  late String file;

  setUp(() {
    dir = tempDir();
    old = openDb('${dir.path}/old.db');
    fresh = openDb('${dir.path}/fresh.db');
    file = '${dir.path}/backup.zip';
  });

  SessionRow record(AppDb db, List<TrackPoint> points, {String name = 'Mine'}) {
    final row = db.createSession(name: name, start: points.first.time);
    db.addPoints(row.key, 0, points);
    db.finishSession(row.key);
    db.setAnalysis(
      row.key,
      detection: 2,
      stats: const TrackStats(runCount: 3, descentM: 900),
      segments: const [],
      areaName: 'See',
      paces: const [(seconds: 60, relaxedSeconds: 80)],
    );
    db.setLiftRides(row.key, [LiftRide(liftId: 'l', start: points.first.time, seconds: 300)]);
    return db.session(row.id)!;
  }

  ImportOutcome restore(AppDb db, [String? path]) =>
      importFiles(db, [(name: 'backup.zip', path: path ?? file)]);

  (int, int, int) counts(ImportOutcome o) =>
      (o.result.imported, o.result.extended, o.result.duplicates);

  List<(double, double?, double?)> places(List<TrackPoint> points) => [
    for (final p in points) (p.lat, p.speed, p.accuracy),
  ];

  test('brings every day to a new phone just as it was, once', () {
    final a = record(old, way(0, 60, rich: true), name: 'Pow; "Tag" 1');
    record(old, way(1440, 1500));
    old.addFinishedSessions('From a file', [way(2880, 2940)]);
    writeBackup(old.path, file);

    final done = restore(fresh);
    expect(counts(done), (3, 0, 0));
    expect(done.result.failed, isEmpty);
    expect(fresh.finishedSessions().map((s) => s.name), ['From a file', 'Mine', 'Pow; "Tag" 1']);
    expect(fresh.finishedSessions().map((s) => s.imported), [true, false, false]);
    final b = fresh.session(a.id)!;
    expect((b.start, b.end, b.areaName, b.stats!.descentM), (a.start, a.end, 'See', 900));
    expect(places(fresh.points(b.key)), places(old.points(a.key)));
    expect(fresh.ownLiftSeconds(), {
      'l': [300, 300],
    });
    expect(fresh.recentRunPaces().length, 2);

    expect(counts(restore(fresh)), (0, 0, 3));
    expect(counts(restore(old)), (0, 0, 3));
    expect(old.finishedSessions().length, 3);

    fresh.undoChange(added: done.added, replaced: done.replaced);
    expect(fresh.finishedSessions(), isEmpty);
    expect(fresh.ownLiftSeconds(), isEmpty);
  });

  test('a deleted day comes back from the bin, not a second time', () {
    final day = record(old, way(0, 60));
    record(old, way(1440, 1500));
    writeBackup(old.path, file);
    List<List<String>> ids() => [
      [for (final s in old.finishedSessions()) s.id],
      [for (final (s, _) in old.deletedSessions()) s.id],
    ];
    final before = ids();
    old.hideSession(day.id);

    final done = restore(old);
    expect(counts(done), (1, 0, 1));
    expect(
      [done.added, done.replaced, done.fromBin],
      [
        <String>[],
        <String>[],
        [day.id],
      ],
    );
    expect(ids(), before);
  });

  test('leaves alone what the phone has already', () {
    final day = record(old, way(0, 60));
    record(old, way(1440, 1500));
    writeBackup(old.path, file);

    // Renamed since, and a new day.
    old.renameSession(day.id, 'Powder');
    record(old, way(2880, 2940), name: 'Today');
    expect(counts(restore(old)), (0, 0, 2));
    expect(old.finishedSessions().map((s) => s.name), ['Today', 'Mine', 'Powder']);

    // Deleted by mistake: comes back.
    old.deleteSession(day.id);
    expect(counts(restore(old)), (1, 0, 1));
    expect(old.finishedSessions().map((s) => s.name), ['Today', 'Mine', 'Mine']);
  });

  test('knows a day that came as GPX before, and brings the better recording', () {
    final day = record(old, way(0, 60, rich: true));
    writeBackup(old.path, file);
    // The export of the same day has no accuracy.
    fresh.addFinishedSessions('Shared', [parseGpx(writeGpx('x', way(0, 60))).single.points]);
    final done = restore(fresh);
    expect(counts(done), (0, 1, 0));
    final only = fresh.finishedSessions().single;
    expect((only.id, only.name, only.imported), (day.id, 'Shared', false));
    fresh.undoChange(added: done.added, replaced: done.replaced);
    expect(fresh.finishedSessions().single.imported, isTrue);

    // Of a day recorded here, only the rest is added.
    final other = openDb('${dir.path}/other.db');
    record(other, way(20, 60), name: 'Here');
    expect(counts(restore(other)), (1, 0, 0));
    expect(other.finishedSessions().map((s) => (s.name, s.imported)), [
      ('Here', false),
      ('Mine', false),
    ]);
  });

  test('holds no group and no running recording', () {
    const keys = ['super-secret-token', 'INVITE22', 'LEFTLATELY', 'COPIED22'];
    StoredMembership(
      server: Uri.parse('https://ski.example'),
      memberId: 'me',
      token: keys[0],
      group: GroupState(
        id: 'g',
        name: 'Crew',
        inviteCode: keys[1],
        expiresAt: t0,
        members: const [],
      ),
    ).write(old);
    old.putJson('pendingLeaves', [
      {'server': 'https://ski.example', 'token': keys[2]},
    ]);
    old.putJson('copiedInvite', 'https://ski.example/j/${keys[3]}');
    old.putJson('settings', {'name': 'Mia'});
    record(old, way(0, 60));
    final running = old.createSession(name: 'Now', start: t0.add(const Duration(days: 3)));
    old.addPoints(running.key, 0, way(4320, 4330));
    writeBackup(old.path, file);
    expect(old.openSession()!.id, running.id);

    final content = ZipDecoder().decodeBytes(File(file).readAsBytesSync()).single.content;
    for (final key in keys) {
      expect(latin1.decode(content), isNot(contains(key)));
    }
    expect(latin1.decode(content), contains('Mia'));
    expect(counts(restore(fresh)), (1, 0, 0));
    expect(StoredMembership.read(fresh), isNull);
    expect(fresh.openSession(), isNull);
    expect(dir.listSync().map((f) => f.path), isNot(contains('$file.db')));
  });

  test('is read whatever its age, but not from the future', () {
    // The bare database, as some file managers unpack it.
    final plain = '${dir.path}/plain.db';
    writeOldDb(plain, version: 1);
    expect(counts(restore(fresh, plain)), (2, 0, 0));

    sqlite3.open(plain)
      ..execute('PRAGMA user_version = 99')
      ..close();
    final result = restore(openDb('${dir.path}/third.db'), plain).result;
    expect((result.tooNew, result.imported), (true, 0));
  });

  test('that is damaged or no backup changes nothing', () {
    record(old, way(0, 300));
    writeBackup(old.path, file);
    final bytes = File(file).readAsBytesSync();
    File(file).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
    expect(restore(fresh).result.failed, ['backup.zip']);
    final foreign = '${dir.path}/foreign.db';
    sqlite3.open(foreign)
      ..execute('CREATE TABLE sessions(a); PRAGMA user_version = 1;')
      ..close();
    expect(restore(fresh, foreign).result.failed, ['backup.zip']);
    expect(fresh.finishedSessions(), isEmpty);
  });

  test('takes its settings to a new phone only, and adds the routes', () async {
    SharedRoute route(String name, int day) => SharedRoute(
      name: name,
      stops: const [],
      byMemberId: '',
      setAt: t0.add(Duration(days: day)),
    );
    await DbSettingsStore(old).update(
      const AppSettings(
        name: 'Mia',
        color: 0x123456,
        units: Units.imperial,
        hidden: {ShownPart.steepness, ShownPart.charts},
        slopeInPercent: true,
        joinShortBreaks: true,
        onboardingDone: true,
        pisteAsked: true,
        refused: {RecordingIssue.batteryOptimization},
      ),
    );
    const bench = OwnPlace(GeoPoint(47.01, 10.3, 2100), 'Bench'),
        oak = OwnPlace(GeoPoint(47, 10.2), 'Oak');
    await DbRouteStore(old)
        .update(RouteBook(saved: [route('Far', 2), route('Near', 1)], places: const [bench, oak]));
    record(old, way(0, 60));
    writeBackup(old.path, file);
    final extras = restore(fresh).extras!;

    final settings = DbSettingsStore(fresh), routes = DbRouteStore(fresh);
    await routes.update(RouteBook(saved: [route('Near', 1)], places: const [oak]));
    final undo = extras.takeOver(settings, routes, firstDays: true);
    final now = readSettings(fresh);
    expect((now.name, now.color, now.units), ('Mia', 0x123456, Units.imperial));
    expect(now.hidden, {ShownPart.steepness, ShownPart.charts});
    expect(now.slopeInPercent, isTrue);
    expect(now.joinShortBreaks, isTrue);
    expect(now.onboardingDone, isFalse);
    expect(now.pisteAsked, isTrue);
    expect(now.refused, isEmpty, reason: 'permissions belong to the phone');
    expect(DbRouteStore(fresh).book.value.saved.map((r) => r.name), ['Far', 'Near']);
    expect(DbRouteStore(fresh).book.value.places, [oak, bench]);
    await undo();
    expect(readSettings(fresh).name, '');
    expect(routes.book.value.saved.map((r) => r.name), ['Near']);
    expect(routes.book.value.places, [oak]);

    extras.takeOver(settings, routes, firstDays: false);
    expect(readSettings(fresh).units, Units.metric);
  });

  test('all days as GPX, one file each, can be read again', () {
    record(old, way(0, 60), name: 'See / Tirol?');
    record(old, way(120, 180), name: 'See / Tirol?');
    writeAllGpx(old.path, file);
    final names = ZipDecoder().decodeBytes(File(file).readAsBytesSync()).map((f) => f.name);
    expect(names, ['2026-01-10 See _ Tirol_.gpx', '2026-01-10 See _ Tirol_ 2.gpx']);
    restore(fresh);
    expect(fresh.finishedSessions().map((s) => s.name), ['See / Tirol?', 'See / Tirol?']);
  });

  test('a big backup is quick', () {
    for (var d = 0; d < 20; d++) {
      record(old, way(d * 1440, d * 1440 + 420, every: 1, rich: true));
    }
    final watch = Stopwatch()..start();
    writeBackup(old.path, file);
    final wrote = watch.elapsedMilliseconds;
    expect(counts(restore(fresh)), (20, 0, 0));
    // ignore: avoid_print
    print(
      '20 days: ${(File(file).lengthSync() / 1e6).toStringAsFixed(1)} MB of '
      '${(File(old.path).lengthSync() / 1e6).toStringAsFixed(1)} MB, written in $wrote ms, '
      'restored in ${watch.elapsedMilliseconds - wrote} ms',
    );
  });
}
