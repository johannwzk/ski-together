import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/backup.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/gpx_import.dart';

import 'helpers.dart';
import 'import_test.dart' show way;

void main() {
  late Directory dir;
  late AppDb db;

  setUp(() {
    dir = tempDir();
    db = openDb('${dir.path}/ski.db');
  });

  Uint8List picture(int n) => Uint8List.fromList([n, 1, 2, 3]);

  SessionRow record(
    AppDb db,
    List<TrackPoint> points, {
    String note = '',
    List<int> photos = const [],
  }) {
    final row = db.createSession(name: 'Mine', start: points.first.time);
    db
      ..addPoints(row.key, 0, points)
      ..finishSession(row.key)
      ..setNote(row.id, note)
      ..addPhotos(row.id, [for (final n in photos) picture(n)]);
    return db.session(row.id)!;
  }

  /// Note and photos of a day, the photos by their first byte.
  (String, List<int>) added(AppDb db, String id) {
    final row = db.session(id)!;
    return (
      row.note,
      [for (final p in db.photoIds()[row.key] ?? const <int>[]) db.photo(p)!.first],
    );
  }

  DateTime minute(int m) => t0.add(Duration(minutes: m));

  test('a deleted photo comes back to its place', () {
    final day = record(db, way(0, 60), photos: [1, 2, 3]);
    final second = db.photoIds()[day.key]![1];
    final undo = db.removePhoto(second)!;
    expect(added(db, day.id), ('', [1, 3]));
    expect(db.removePhoto(second), isNull);
    undo();
    undo();
    expect(added(db, day.id), ('', [1, 2, 3]));
    db.addPhotos('gone', [picture(9)]);
    expect(db.photoIds(), hasLength(1));
  });

  test('note and photos come along when a day is cut, split and joined', () {
    final day = record(db, way(0, 60), note: 'Powder', photos: [1, 2]);
    db.cut(day.id, minute(0), minute(50));
    expect(added(db, day.id), ('Powder', [1, 2]));

    final [first, second] = db.split(day.id, minute(30))!;
    expect(added(db, first), ('Powder', [1, 2]));
    expect(added(db, second), ('', <int>[]));

    db
      ..setNote(second, 'Fog')
      ..addPhotos(second, [picture(2), picture(3)]);
    final joined = db.join(second, first)!;
    expect(added(db, joined), ('Powder\n\nFog', [1, 2, 3]));

    db.undoChange(added: [joined], replaced: [first, second]);
    expect(added(db, second), ('Fog', [2, 3]));
    db.undoChange(added: [first, second], replaced: [day.id]);
    expect(added(db, day.id), ('Powder', [1, 2]));
  });

  group('a backup', () {
    late AppDb fresh;
    late String file;

    setUp(() {
      fresh = openDb('${dir.path}/fresh.db');
      file = '${dir.path}/backup.zip';
    });

    ImportOutcome restore(AppDb db) => importFiles(db, [(name: 'backup.zip', path: file)]);

    test('has the notes and photos in it', () {
      final day = record(db, way(0, 60), note: 'Powder', photos: [1, 2]);
      writeBackup(db.path, file);
      restore(fresh);
      restore(fresh);
      expect(fresh.finishedSessions(), hasLength(1));
      expect(added(fresh, day.id), ('Powder', [1, 2]));
    });

    test('adds what a day has none of, and leaves the rest as it is', () {
      final a = record(db, way(0, 60), note: 'Old', photos: [1]);
      final b = record(db, way(1440, 1500), note: 'Old', photos: [1]);
      writeBackup(db.path, file);
      db.setNote(a.id, 'New');
      db.removePhoto(db.photoIds()[a.key]!.single);
      db.setNote(b.id, '');
      db.addPhotos(b.id, [picture(2)]);
      restore(db);
      expect(added(db, a.id), ('New', [1]));
      expect(added(db, b.id), ('Old', [1, 2]));
    });
  });

  test('a longer recording of the day takes over what was written to the shorter one', () {
    db.addFinishedSessions('Short', [way(0, 30)]);
    final short = db.finishedSessions().single;
    db
      ..setNote(short.id, 'Powder')
      ..addPhotos(short.id, [picture(1)]);
    final whole = File('${dir.path}/day.gpx')..writeAsStringSync(writeGpx('Whole', way(0, 60)));
    final done = importFiles(db, [(name: 'day.gpx', path: whole.path)]);
    expect(done.result.extended, 1);
    expect(added(db, db.finishedSessions().single.id), ('Powder', [1]));
    db.undoChange(added: done.added, replaced: done.replaced);
    expect(added(db, short.id), ('Powder', [1]));
  });
}
