import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/backup.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/packed_track.dart';
import 'package:skitogether/data/route_store.dart';
import 'package:skitogether/data/saved_days.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/group/kept_invite.dart';
import 'package:skitogether/group/membership.dart';
import 'package:sqlite3/sqlite3.dart' show SqlError, SqliteException, sqlite3;

import 'helpers.dart';
import 'old_schema.dart';

const _secrets = [
  'super-secret-token',
  'INVITE22',
  'LEFTLATELY',
  'COPIED22',
  'member-4711',
  'Jonas',
];

final _membership = {
  'memberId': _secrets[4],
  'token': _secrets[0],
  'group': {
    'id': 'g',
    'name': 'Crew',
    'inviteCode': _secrets[1],
    'expiresAt': t0.millisecondsSinceEpoch,
    'members': [
      {'id': 'x', 'name': _secrets[5], 'color': 1},
    ],
  },
  'server': 'https://ski.example',
  'updatedAt': t0.millisecondsSinceEpoch,
  'sharingPaused': true,
};

/// As it lay in the database of 0.2.1 and 0.3.0.
final _oldValues = {
  'settings': jsonEncode({
    'name': _secrets[5],
    'units': 'imperial',
    'onboardingDone': true,
    'lastServer': 'https://ski.example',
    'refused': ['batteryOptimization'],
  }),
  'routes': jsonEncode({
    'saved': [
      {'name': 'Far', 'stops': <Object>[], 'by': _secrets[4], 'setAt': 1},
    ],
    'following': {'name': 'Near', 'stops': <Object>[], 'by': _secrets[4], 'setAt': 2},
  }),
  'membership': jsonEncode(_membership),
  'pendingLeaves': jsonEncode([
    {'server': 'https://ski.example', 'token': _secrets[2]},
  ]),
  'copiedInvite': jsonEncode('https://ski.example/j/${_secrets[3]}'),
  'clipboardChecked': 'true',
  'skiTimes': jsonEncode({'from': 540, 'to': 960, 'days': <int>[]}),
};

/// A day as a phone records it, every second, with all the noise there is.
List<TrackPoint> realDay(int day, {int hours = 7}) {
  final noise = Random(day);
  double about(double v, double by) => v + (noise.nextDouble() - 0.5) * by;
  var ms = t0.add(Duration(days: day)).millisecondsSinceEpoch;
  return [
    for (var s = 0; s < hours * 3600; s++)
      TrackPoint(
        time: DateTime.fromMillisecondsSinceEpoch(ms += 990 + noise.nextInt(20), isUtc: true),
        lat: 47 + 0.03 * sin(s / 700) + about(0, 1e-6),
        lon: 10 + 0.03 * cos(s / 1100) + about(0, 1e-6),
        ele: about(2000 + 300 * sin(s / 700), 0.4),
        speed: max(0, about(8 + 5 * sin(s / 40), 0.8)),
        accuracy: about(5, 2),
        pressure: about(790 - 30 * sin(s / 700), 0.05),
      ),
  ];
}

int _count(AppDb db, String key) => db.getJson(key) as int? ?? 0;

/// Beside the days, on this phone alone, and both in one go.
void _countUp(AppDb db) {
  for (var i = 0; i < 100; i++) {
    for (final keys in [
      ['skiTimes', 'help'],
      ['membership'],
    ]) {
      _patiently(
        () => db.transaction(() {
          for (final key in keys) {
            db.putJson(key, _count(db, key) + 1);
          }
        }),
      );
    }
  }
}

/// In tests Dart's profiler wakes SQLite from its waiting all the time, so that it gives up much
/// too early. The released app has no profiler.
void _patiently(void Function() body) {
  while (true) {
    try {
      return body();
    } on SqliteException catch (e) {
      if (e.resultCode != SqlError.SQLITE_BUSY) rethrow;
    }
  }
}

void main() {
  late Directory dir;
  late AppDb db;

  String place(String phone) => (Directory('${dir.path}/$phone')..createSync()).path;
  AppDb phone(String name) => openDb('${place(name)}/ski.db');

  setUp(() {
    dir = tempDir();
    db = phone('old');
  });

  SessionRow record(AppDb db, List<TrackPoint> points, {String name = 'Mine', String note = ''}) {
    final row = db.createSession(name: name, start: points.first.time);
    db
      ..addPoints(row.key, 0, points)
      ..finishSession(row.key)
      ..setLiftRides(row.key, [LiftRide(liftId: 'l', start: points.first.time, seconds: 300)])
      ..setNote(row.id, note);
    return db.session(row.id)!;
  }

  List<File> saved(AppDb db) => [
    for (final f in Directory(savedDaysFolder(db.path)).listSync().whereType<File>())
      if (p.basename(f.path) != 'app.json') f,
  ];

  /// What Android does: only this folder gets to the new phone.
  AppDb newPhone(AppDb from, [String name = 'new']) {
    final to = '${place(name)}/ski.db';
    final folder = Directory(savedDaysFolder(to))..createSync();
    for (final f in Directory(savedDaysFolder(from.path)).listSync().whereType<File>()) {
      f.copySync(p.join(folder.path, p.basename(f.path)));
    }
    return openDb(to);
  }

  group('a group from before', () {
    for (final version in [1, 2]) {
      test('stays, but out of the file with the days (database $version)', () {
        final path = '${place('update')}/ski.db';
        writeOldDb(path, version: version, running: true, values: _oldValues);
        for (var i = 0; i < 2; i++) {
          final now = openDb(path);
          final m = StoredMembership.read(now)!;
          expect((m.token, m.memberId, m.sharingPaused), (_secrets[0], _secrets[4], true));
          expect(m.group.members.single.name, _secrets[5]);
          expect(now.getJson('pendingLeaves'), [
            {'server': 'https://ski.example', 'token': _secrets[2]},
          ]);
          expect(now.getJson('clipboardChecked'), true);
          final settings = readSettings(now);
          expect((settings.name, settings.units), (_secrets[5], Units.imperial));
          expect((settings.lastServer, settings.onboardingDone), ('https://ski.example', true));
          expect(settings.refused, {RecordingIssue.batteryOptimization});
          expect(DbRouteStore(now).book.value.following!.name, 'Near');
          expect(now.skiTimesLikeKept, 540);
          expect(now.finishedSessions(), hasLength(2));
        }
        // Not while recording, and then for good.
        final now = openDb(path)..wipeMoved();
        now
          ..finishSession(now.openSession()!.key)
          ..wipeMoved();
        for (final file in [path, '$path-wal']) {
          final text = latin1.decode(File(file).readAsBytesSync());
          for (final secret in _secrets) {
            expect(text, isNot(contains(secret)), reason: file);
          }
        }
        expect(now.finishedSessions(), hasLength(3));
        expect(StoredMembership.read(openDb(path))!.token, _secrets[0]);
      });
    }

    test('is not lost when the phone goes off in between, nor comes back once left', () {
      final path = '${place('update')}/ski.db';
      writeOldDb(path, version: 2, values: _oldValues);
      openDb(path);
      // The second file was written, but the first still has everything.
      sqlite3.open(KeptApart.pathFor(path))
        ..execute("DELETE FROM kv WHERE k = 'apart'")
        ..close();
      final raw = sqlite3.open(path);
      for (final e in _oldValues.entries) {
        raw.execute('INSERT OR REPLACE INTO kv VALUES(?, ?)', [e.key, e.value]);
      }
      raw.close();
      final now = openDb(path);
      expect(StoredMembership.read(now)!.token, _secrets[0]);
      StoredMembership.clear(now);
      expect(StoredMembership.read(openDb(path)), isNull);
    });

    test('the recorder and the open app never undo what the other wrote', () async {
      await Future.wait([for (var i = 0; i < 3; i++) db.offThread(_countUp)]);
      for (final key in ['skiTimes', 'help', 'membership']) {
        expect(_count(db, key), 300, reason: key);
      }
    });

    test('a value nobody thought of stays on the phone', () {
      db.putJson('something new', _secrets[0]);
      expect(db.getJson('something new'), _secrets[0]);
      final raw = sqlite3.open(db.path);
      expect(raw.select('SELECT k FROM kv'), isEmpty);
      raw.close();
    });
  });

  test('numbers come back as they were', () {
    final random = Random(1);
    final columns = [
      [for (var i = 0; i < 500; i++) 1767261600000 + i * 1000 + random.nextInt(9)],
      [null, 0, -1, 1, null, 1 << 40, -(1 << 40), 63, 64, -64, null],
      <int?>[],
      [for (var i = 0; i < 500; i++) i % 7 == 0 ? null : random.nextInt(1 << 31) - (1 << 30)],
    ];
    for (final steady in [true, false]) {
      final packer = NumberPacker();
      for (final c in columns) {
        packer.add(c, steady: steady);
      }
      final unpacker = NumberUnpacker(packer.takeBytes());
      for (final c in columns) {
        expect(unpacker.take(c.length, steady: steady), c);
      }
    }
  });

  test('a new phone gets every day, the settings and the routes, and nobody\'s group', () async {
    await DbSettingsStore(db).update(
      AppSettings(
        name: _secrets[5],
        lastServer: 'https://ski.example',
        units: Units.imperial,
        onboardingDone: true,
        refused: const {RecordingIssue.batteryOptimization},
      ),
    );
    db
      ..putJson('membership', _membership)
      ..putJson('copiedInvite', _secrets[3]);
    final route = SharedRoute(name: 'Far', stops: const [], byMemberId: _secrets[4], setAt: t0);
    await DbRouteStore(db).update(RouteBook(saved: [route], following: route));
    final plain = record(db, skiRun(300), name: 'Plain "day"', note: 'Fresh snow\nand sun');
    final day = record(db, realDay(1, hours: 1));
    db
      ..cut(day.id, day.start.add(const Duration(minutes: 10)), day.end)
      ..addPhotos(day.id, [
        Uint8List.fromList([1, 2, 3]),
      ]);
    final running = db.createSession(name: 'Now', start: t0.add(const Duration(days: 3)));
    db.addPoints(running.key, 0, [fix(0), fix(1)]);
    saveDays(db);

    expect(saved(db), hasLength(2));
    for (final f in Directory(savedDaysFolder(db.path)).listSync().whereType<File>()) {
      final bytes = f.readAsBytesSync();
      final text = latin1.decode(f.path.endsWith('.json') ? bytes : gzip.decode(bytes));
      for (final secret in [..._secrets, 'ski.example']) {
        expect(text, isNot(contains(secret)), reason: f.path);
      }
    }

    final fresh = newPhone(db);
    takeOverSettings(fresh);
    final settings = readSettings(fresh);
    expect((settings.units, settings.onboardingDone), (Units.imperial, true));
    expect((settings.name, settings.lastServer), ('', ''));
    expect(settings.refused, isEmpty);
    expect(DbRouteStore(fresh).book.value.saved.single.name, 'Far');

    var steps = 0;
    restoreDays(fresh, onDay: () => steps++);
    expect(steps, 2);
    expect(StoredMembership.read(fresh), isNull);
    expect(fresh.openSession(), isNull);
    final [b, a] = fresh.finishedSessions();
    expect(
      (a.id, a.name, a.note, a.start, a.end),
      (plain.id, 'Plain "day"', 'Fresh snow\nand sun', plain.start, plain.end),
    );
    expect((b.id, b.edited), (day.id, true));
    for (final (before, after) in [(plain.key, a.key), (day.key, b.key)]) {
      for (final (x, y) in [
        (db.points(before), fresh.points(after)),
        (db.wholeTrack(before), fresh.wholeTrack(after)),
      ]) {
        expect(y.map((p) => p.time), x.map((p) => p.time));
        for (final (i, p) in x.indexed) {
          expect(y[i].lat, closeTo(p.lat, 6e-8));
          expect(y[i].lon, closeTo(p.lon, 6e-8));
          expect(y[i].ele, closeTo(p.ele!, 0.006));
          expect(y[i].speed, closeTo(p.speed!, 0.006));
          expect(y[i].pressure, p.pressure == null ? isNull : closeTo(p.pressure!, 0.0006));
        }
      }
    }
    expect(fresh.ownLiftSeconds(), {
      'l': [300, 300],
    });

    // The new phone goes on with the same folder.
    final names = [for (final f in saved(fresh)) p.basename(f.path)]..sort();
    saveDays(fresh);
    expect([for (final f in saved(fresh)) p.basename(f.path)]..sort(), names);
  });

  test('an open invite gets into nothing that leaves the phone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final invite = Invite(server: Uri.parse('https://ski.example'), code: 'QWER2345');
    record(db, skiRun(300));
    final pending = ValueNotifier<Invite?>(null);
    keepUntilAnswered(pending, db..putJson('clipboardChecked', true));
    pending.value = invite;
    saveDays(db);
    final backup = '${place('backup')}/backup.zip';
    writeBackup(db.path, backup);

    bool holds(List<int> bytes) => latin1.decode(bytes).contains(invite.code);
    List<int> read(String path) => File(path).readAsBytesSync();
    final phone = KeptApart.pathFor(db.path);
    expect([phone, '$phone-wal'].any((f) => holds(read(f))), isTrue, reason: 'it is kept');
    // What Android copies, see data_extraction_rules.xml.
    for (final path in [db.path, '${db.path}-wal']) {
      expect(holds(read(path)), isFalse, reason: path);
    }
    final folder = Directory(savedDaysFolder(db.path)).listSync().whereType<File>();
    expect(folder, isNotEmpty);
    for (final f in folder) {
      final bytes = read(f.path);
      expect(holds(f.path.endsWith('.json') ? bytes : gzip.decode(bytes)), isFalse, reason: f.path);
    }
    expect(holds(ZipDecoder().decodeBytes(read(backup)).single.content), isFalse);

    for (final rules in ['backup_rules', 'data_extraction_rules']) {
      final xml = File('android/app/src/main/res/xml/$rules.xml').readAsStringSync();
      final paths = RegExp('path="([^"]*)"').allMatches(xml).map((m) => m[1]);
      expect({'saved/', 'ski.db', 'ski.db-wal'}, containsAll(paths), reason: rules);
      expect(paths, isNotEmpty);
    }
  });

  test('the folder follows what happens to a day', () {
    final a = record(db, skiRun(300)), b = record(db, realDay(1, hours: 1));
    saveDays(db);
    Set<String> names() => {for (final f in saved(db)) p.basename(f.path)};
    final before = names();
    saveDays(db);
    expect(names(), before);
    db.renameSession(a.id, 'Powder');
    saveDays(db);
    expect(names().intersection(before), hasLength(1));
    expect(names(), hasLength(2));
    db.hideSession(b.id);
    saveDays(db);
    expect(names(), hasLength(1));
    db.undoChange(replaced: [b.id]);
    final parts = db.split(b.id, b.start.add(const Duration(minutes: 30)))!;
    saveDays(db);
    expect(names(), hasLength(3));
    expect(names().where((n) => parts.any(n.contains)), hasLength(2));
  });

  test('nothing is thrown away before it was read, and what is damaged is left out', () {
    for (var d = 0; d < 4; d++) {
      record(db, realDay(d, hours: 1), name: 'Day $d');
    }
    saveDays(db);
    final fresh = newPhone(db);
    final files = saved(fresh)..sort((a, b) => a.path.compareTo(b.path));
    files[1].writeAsBytesSync(files[1].readAsBytesSync().sublist(0, 5000));
    files[2].writeAsStringSync('nonsense');

    // Today is recorded here before the days are back.
    record(fresh, realDay(9, hours: 1), name: 'Today');
    saveDays(fresh);
    expect(saved(fresh), hasLength(4));

    // Stopped after the first one.
    expect(
      () => restoreDays(fresh, onDay: () => throw const FileSystemException('full')),
      throwsA(isA<FileSystemException>()),
    );
    saveDays(fresh);
    expect(saved(fresh), hasLength(4));

    restoreDays(fresh);
    expect(fresh.finishedSessions().map((s) => s.name), ['Today', 'Day 3', 'Day 0']);
    restoreDays(fresh);
    saveDays(fresh);
    expect(saved(fresh), hasLength(3));
    expect(fresh.finishedSessions(), hasLength(3));
  });

  test('stays below what Android takes, with the newest days', () {
    for (var d = 0; d < 6; d++) {
      record(db, realDay(d), name: 'Day $d');
    }
    // As many photos and maps as anybody has.
    db.addPhotos(db.finishedSessions().first.id, [Uint8List(5 << 20)]);
    final watch = Stopwatch()..start();
    saveDays(db);
    final bytes = saved(db).fold(0, (sum, f) => sum + f.lengthSync());
    expect(saved(db), hasLength(6));
    expect(bytes ~/ 6, lessThan(300000));
    // ignore: avoid_print
    print('a day of 7 hours: ${bytes ~/ 6000} KB, ${watch.elapsedMilliseconds ~/ 6} ms');

    saveDays(db, most: bytes ~/ 2);
    expect(saved(db), hasLength(3));
    final fresh = newPhone(db);
    restoreDays(fresh);
    expect(fresh.finishedSessions().map((s) => s.name), ['Day 5', 'Day 4', 'Day 3']);
  });
}

extension on AppDb {
  Object? get skiTimesLikeKept => (getJson('skiTimes')! as Map)['from'];
}
