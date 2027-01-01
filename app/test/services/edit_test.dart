import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/analysis.dart';
import 'package:skitogether/data/backup.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/gpx_import.dart';
import 'package:skitogether/data/session_store.dart';
import 'package:skitogether/map/map_repository.dart';

import 'helpers.dart';
import 'import_test.dart' show way;

void main() {
  late Directory dir;
  late AppDb db;

  setUp(() {
    dir = tempDir();
    db = openDb('${dir.path}/ski.db');
  });

  SessionRow record(List<TrackPoint> points, {String name = 'Mine'}) {
    final row = db.createSession(name: name, start: points.first.time);
    db.addPoints(row.key, 0, points);
    db.finishSession(row.key);
    return db.session(row.id)!;
  }

  DateTime minute(int m) => t0.add(Duration(minutes: m));
  List<DateTime> times(List<TrackPoint> points) => [for (final p in points) p.time];
  (DateTime, DateTime) span(SessionRow r) => (r.start, r.end);

  group('cut', () {
    test('hides the ends, and brings them back', () {
      final day = record(way(0, 60));
      final all = db.points(day.key);
      expect(db.cut(day.id, minute(10), minute(50)), isTrue);
      final now = db.session(day.id)!;
      expect(span(now), (minute(10), minute(50)));
      expect(now.edited, isTrue);
      expect(db.points(day.key).first.time, minute(10));
      expect(times(db.wholeTrack(day.key)), times(all));
      // Wider again than before, without the page knowing what was cut.
      expect(db.cut(day.id, all.first.time, all.last.time), isTrue);
      expect(times(db.points(day.key)), times(all));
    });

    test('leaves a day alone of which nothing would be left', () {
      final day = record(way(0, 60));
      expect(db.cut(day.id, minute(200), minute(300)), isFalse);
      expect(db.points(day.key), hasLength(db.wholeTrack(day.key).length));
      expect(db.cut('gone', minute(0), minute(10)), isFalse);
    });
  });

  group('split', () {
    test('makes two days, with what was cut off before, and one again', () {
      final day = record(way(0, 60), name: 'Pow');
      final all = times(db.points(day.key));
      db.setLiftRides(day.key, [
        LiftRide(liftId: 'a', start: minute(5), seconds: 300),
        LiftRide(liftId: 'b', start: minute(40), seconds: 200),
      ]);
      db.markLiftRidesSent([LiftRide(liftId: 'a', start: minute(5), seconds: 300)]);
      db.cut(day.id, minute(0), minute(55));
      final ids = db.split(day.id, minute(30))!;
      final [first, second] = [for (final id in ids) db.session(id)!];
      expect([first.name, second.name], ['Pow', 'Pow']);
      expect([first.imported, second.imported], [false, false]);
      expect(second.start, minute(30));
      expect(second.end, minute(55));
      expect([...times(db.wholeTrack(first.key)), ...times(db.wholeTrack(second.key))], all);
      expect(db.finishedSessions(), hasLength(2));
      // Neither ride counts twice, and none is sent again.
      expect(db.ownLiftSeconds(), {
        'a': [300],
        'b': [200],
      });
      expect([for (final r in db.unsentLiftRides(t0)) r.liftId], ['b']);

      expect(db.undoChange(added: ids, replaced: [day.id]), isTrue);
      expect(db.finishedSessions().single.id, day.id);
      expect(db.points(day.key).last.time, minute(55));
    });

    test('refuses an empty half', () {
      final day = record(way(0, 60));
      expect(db.split(day.id, minute(0)), isNull);
      expect(db.split(day.id, minute(90)), isNull);
      expect(db.finishedSessions().single.id, day.id);
    });
  });

  group('join', () {
    test('puts morning and afternoon together, whichever is asked for first', () {
      final late = record(way(120, 180), name: 'Afternoon');
      final early = record(way(0, 60), name: 'Morning');
      final joined = db.session(db.join(late.id, early.id)!)!;
      expect(joined.name, 'Morning');
      expect(span(joined), (early.start, late.end));
      expect(times(db.points(joined.key)), [
        ...times(db.points(early.key)),
        ...times(db.points(late.key)),
      ]);
      expect(db.finishedSessions(), hasLength(1));
      expect(db.undoChange(added: [joined.id], replaced: [late.id, early.id]), isTrue);
      expect(db.finishedSessions(), hasLength(2));
    });

    test('shows each moment once, from the better recording, and keeps the other', () {
      final watch = record(way(0, 60));
      final phone = record(way(30, 90, rich: true));
      final joined = db.join(watch.id, phone.id)!;
      final row = db.session(joined)!;
      final shown = db.points(row.key);
      expect(span(row), (watch.start, phone.end));
      for (final p in shown) {
        expect(p.accuracy != null, !p.time.isBefore(phone.start), reason: '${p.time}');
      }
      expect(times(shown), [...times(shown)]..sort());
      expect(times(shown).toSet(), hasLength(shown.length));
    });

    test('what was cut off between the two stays away when the ends come back', () {
      final early = record(way(0, 60));
      final late = record(way(120, 180));
      db.cut(early.id, minute(10), minute(40));
      final row = db.session(db.join(early.id, late.id)!)!;
      final whole = db.wholeTrack(row.key);
      expect(whole.first.time, minute(0));
      expect(
        whole.where((p) => p.time.isAfter(minute(40)) && p.time.isBefore(late.start)),
        isEmpty,
      );
      db.cut(row.id, whole.first.time, whole.last.time);
      expect(times(db.points(row.key)), times(whole));
    });

    test('needs two days', () {
      final day = record(way(0, 60));
      expect(db.join(day.id, day.id), isNull);
      expect(db.join(day.id, 'gone'), isNull);
      expect(db.finishedSessions(), hasLength(1));
    });
  });

  test('a computation from before a cut is not stored', () {
    final day = record(way(0, 60));
    final before = db.points(day.key);
    db.cut(day.id, minute(10), minute(50));
    bool store(List<TrackPoint> points) => db.setAnalysis(
      day.key,
      points: points,
      detection: 2,
      stats: const TrackStats(runCount: 9),
      segments: const [],
    );
    expect(store(before), isFalse);
    expect(db.session(day.id)!.stats, isNull);
    expect(store(db.points(day.key)), isTrue);
  });

  group('a deleted day', () {
    Set<String> bin() => {for (final (day, _) in db.deletedSessions()) day.id};
    Set<String> shown() => {for (final s in db.finishedSessions()) s.id};
    DateTime after(int days) => t0.add(Duration(days: days));

    test('stays in the bin for 30 days, over every start of the app', () {
      final day = record(way(0, 60)), other = record(way(100, 160));
      db.hideSession(day.id, now: t0);
      db.dropReplaced(now: after(29));
      expect(
        [bin(), shown()],
        [
          {day.id},
          {other.id},
        ],
      );
      expect(db.undoChange(replaced: [day.id]), isTrue);
      expect(
        [bin(), shown()],
        [
          isEmpty,
          {day.id, other.id},
        ],
      );
      expect(db.wholeTrack(day.key), isNotEmpty);

      db.dropReplaced(now: after(200));
      db.hideSession(day.id, now: after(200));
      db.dropReplaced(now: after(231));
      expect(bin(), isEmpty);
      expect(db.session(day.id), isNull);
      expect(db.undoChange(replaced: [day.id]), isFalse);
    });

    test('is not mixed up with one that gave way to others', () {
      final day = record(way(0, 60));
      db.dropReplaced(now: t0);
      final [a, b] = db.split(day.id, minute(30))!;
      db.hideSession(a, now: t0);
      db.dropReplaced(now: t0);
      expect(
        [bin(), shown()],
        [
          {a},
          {b},
        ],
      );
      expect(db.session(day.id), isNull);
    });

    test('from just before there was a bin is still there', () {
      final deleted = record(way(0, 60)), halved = record(way(100, 160));
      final parts = db.split(halved.id, minute(130))!;
      db.hideSession(deleted.id);
      db.putJson('deleted', null);
      db.dropReplaced(now: t0);
      expect(
        [bin(), shown()],
        [
          {deleted.id},
          {...parts},
        ],
      );
      expect(db.session(halved.id), isNull);
    });

    test('is shown by the store, and comes back with all there was', () async {
      final maps = MapRepository(
        dir: '${dir.path}/map',
        client: MockClient((_) => throw const SocketException('offline')),
      );
      DbSessionStore open() => DbSessionStore(
        db: db,
        analyzer: SessionAnalyzer(db: db, maps: maps),
      );
      final day = record(skiRun(1200));
      final store = open();
      await store.refresh();
      final before = store.sessions.value.single.stats.descentM;
      await store.setNote(day.id, 'Powder');
      await store.delete(day.id);
      expect(store.sessions.value, isEmpty);

      final again = open();
      final (day: kept, :at) = again.deleted.value.single;
      expect((kept.note, kept.stats.descentM), ('Powder', before));
      expect(DateTime.now().difference(at).inMinutes, 0);
      await again.bringBack(day.id);
      expect(again.deleted.value, isEmpty);
      expect(again.sessions.value.single.stats.descentM, before);

      await again.delete(day.id);
      await again.deleteForGood(day.id);
      expect([...again.deleted.value, ...again.sessions.value], isEmpty);
      expect(db.session(day.id), isNull);
    });
  });

  test('an edited day survives backup and restore, and no older file brings back the rest', () {
    final day = record(way(0, 60));
    final file = '${dir.path}/backup.zip';
    writeBackup(db.path, file);
    db.cut(day.id, minute(10), minute(50));
    ImportOutcome restore(AppDb to) => importFiles(to, [(name: 'b.zip', path: file)]);
    expect(restore(db).result.duplicates, 1);
    expect(db.points(day.key).first.time, minute(10));

    final ids = db.split(day.id, minute(30))!;
    db.dropReplaced();
    expect(restore(db).result.duplicates, 1);
    expect(db.finishedSessions().map((s) => s.id), unorderedEquals(ids));

    writeBackup(db.path, file);
    final fresh = openDb('${dir.path}/fresh.db');
    expect(restore(fresh).result.imported, 1);
    expect(fresh.finishedSessions(), hasLength(2));
    final first = fresh.finishedSessions().last;
    expect(first.edited, isTrue);
    expect(fresh.wholeTrack(first.key).first.time, minute(0));
  });

  test('the numbers follow at once, without a network', () async {
    final maps = MapRepository(
      dir: '${dir.path}/map',
      client: MockClient((_) => throw const SocketException('offline')),
    );
    final store = DbSessionStore(
      db: db,
      analyzer: SessionAnalyzer(db: db, maps: maps),
    );
    final day = record(skiRun(1200));
    await store.refresh();
    final whole = (await store.load(day.id))!;
    expect(whole.summary.stats.runCount, 1);

    final undo = await store.cut(day.id, minute(0), minute(10));
    final cut = store.sessions.value.single;
    expect(cut.end, minute(10));
    expect(cut.stats.descentM, closeTo(whole.summary.stats.descentM / 2, 60));
    expect((await store.load(day.id))!.segments.last.endIndex, lessThanOrEqualTo(600));
    expect(await store.wholeTrack(day.id), hasLength(1200));
    await undo!();
    expect(store.sessions.value.single.stats.descentM, whole.summary.stats.descentM);

    final back = await store.split(day.id, minute(12));
    expect(store.sessions.value, hasLength(2));
    final ids = [for (final s in store.sessions.value) s.id];
    final apart = await store.join(ids[0], ids[1]);
    expect(store.sessions.value.single.stats.runCount, 1);
    await apart!();
    await back!();
    expect(store.sessions.value.single.id, day.id);

    final keep = await store.delete(day.id);
    expect(store.sessions.value, isEmpty);
    await keep!();
    expect(store.sessions.value.single.id, day.id);
    await store.refresh();
  });
}
