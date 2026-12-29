import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/data/gpx_import.dart';

import 'helpers.dart';

/// Hours of skiing in curves, one point every [every] seconds, minutes counted from [t0].
List<TrackPoint> way(int fromMin, int toMin, {int every = 5, double aside = 0, bool rich = false}) {
  final noise = Random(fromMin + every);
  return [
    for (var s = fromMin * 60; s <= toMin * 60; s += every)
      TrackPoint(
        time: t0.add(Duration(seconds: s)),
        lat: 45 + 0.03 * sin(s / 700) + (noise.nextDouble() - 0.5) * 5 / 111195,
        lon: 1 + 0.03 * cos(s / 1100) + aside / 78626,
        ele: 2000 + 300 * sin(s / 700),
        speed: rich ? 8 : null,
        accuracy: rich ? 4 : null,
      ),
  ];
}

void main() {
  late Directory dir;
  late AppDb db;

  setUp(() {
    dir = tempDir();
    db = openDb('${dir.path}/ski.db');
  });

  Uint8List gpx(List<TrackPoint> points, [String name = 'Day']) =>
      utf8.encode(writeGpx(name, points));

  ImportFile file(String name, List<int> bytes) {
    final path = '${dir.path}/${Random().nextInt(1 << 32)}';
    File(path).writeAsBytesSync(bytes);
    return (name: name, path: path);
  }

  Uint8List zip(Map<String, List<int>> files) {
    final archive = Archive();
    files.forEach((name, bytes) => archive.addFile(ArchiveFile.bytes(name, bytes)));
    return ZipEncoder().encodeBytes(archive);
  }

  ImportOutcome import(List<List<TrackPoint>> tracks) =>
      importFiles(db, [for (final (i, t) in tracks.indexed) file('$i.gpx', gpx(t, 'T$i'))]);

  (int, int, int) counts(ImportOutcome o) =>
      (o.result.imported, o.result.extended, o.result.duplicates);

  /// Saved sessions as minutes after [t0], oldest first.
  List<(int, int)> saved() => [
    for (final s in db.finishedSessions().reversed)
      (s.start.difference(t0).inMinutes, s.end.difference(t0).inMinutes),
  ];

  /// As the recorder leaves it.
  void record(List<TrackPoint> points) {
    final row = db.createSession(name: 'Mine', start: points.first.time);
    db.addPoints(row.key, 0, points);
    db.finishSession(row.key);
  }

  group('reading', () {
    test('finds GPX by its content, also in zips in zips, and names the rest', () {
      const day = 24 * 60;
      List<int> at(int d) => gpx(way(d * day, d * day + 60));
      final text = utf8.decode(at(4));
      final utf16 = [
        0xff, 0xfe, //
        for (final c in text.codeUnits) ...[c & 0xff, c >> 8],
      ];
      final steps = <ImportProgress>[];
      final result = importFiles(db, [
        file('plain', at(0)),
        file(
          'all.zip',
          zip({
            'days/a.GPX': at(1),
            'days/b.gpx (1).xml': at(2),
            'more.zip': zip({'c.gpx': at(3)}),
            'd.txt': utf16,
            'e.gpx.gz': gzip.encode(at(5)),
            'photo.jpg': [for (var i = 0; i < 5000; i++) i * 7 % 256],
            '.hidden': [1],
            '__MACOSX/days/a.GPX': [1],
          }),
        ),
        file('broken.zip', [0x50, 0x4b, 3, 4, 9, 9, 9]),
        file('page.gpx', utf8.encode('<html>')),
        file('empty.gpx', []),
      ], onProgress: steps.add).result;
      expect(result.imported, 6);
      expect(result.failed, ['broken.zip', 'photo.jpg', 'page.gpx', 'empty.gpx']);
      expect(steps.first, (done: 0, total: 9));
      expect(steps.last, (done: 9, total: 9));
      expect(steps.length, 10);
    });

    test('one long track with several days, or in the wrong order, becomes its days', () {
      final days = [...way(0, 60), ...way(1440, 1500), ...way(2880, 2940)];
      expect(counts(import([days.reversed.toList()])), (3, 0, 0));
      expect(saved(), [(0, 60), (1440, 1500), (2880, 2940)]);
    });

    test('goes on without the screen, and a file without its bytes is only named', () async {
      final steps = <ImportProgress>[];
      final done = await importOffThread(db.path, [
        file('a.gpx', gpx(way(0, 60))),
        (name: 'gone.gpx', path: '${dir.path}/gone'),
      ], steps.add);
      expect(done.result.failed, ['gone.gpx']);
      expect(done.added, [db.finishedSessions().single.id]);
      expect(steps.last, (done: 1, total: 1));
    });
  });

  group('doubles', () {
    test('a second import adds nothing', () {
      final files = [way(0, 60), way(1440, 1500), way(1600, 1700)];
      expect(counts(import(files)), (2, 0, 0));
      expect(counts(import(files)), (0, 0, 3));
      expect(saved().length, 3);
    });

    test('of a part, a thin copy and the whole, the whole stays, in any order', () {
      final files = [way(60, 120), way(0, 240, every: 60), way(0, 240, rich: true)];
      for (final order in [
        [0, 1, 2],
        [2, 1, 0],
        [1, 0, 2],
        [1, 2, 0],
      ]) {
        expect(counts(import([for (final i in order) files[i]])), (1, 0, 2), reason: '$order');
        final only = db.finishedSessions().single;
        expect(db.points(only.key).length, files[2].length, reason: '$order');
        db.deleteSession(only.id);
      }
    });

    test('a longer file takes the place of an older import, until it is undone', () {
      import([way(60, 120)]);
      db.renameSession(db.finishedSessions().single.id, 'Powder');
      final longer = import([way(0, 240)]);
      expect(counts(longer), (0, 1, 0));
      expect(saved(), [(0, 240)]);
      expect(db.finishedSessions().single.name, 'Powder');
      expect(db.openSession(), isNull);

      db.undoImport(added: longer.added, replaced: longer.replaced);
      expect(saved(), [(60, 120)]);

      import([way(0, 240)]);
      db.dropReplaced();
      expect(saved(), [(0, 240)]);
    });

    test('what this phone recorded stays, and only the rest of the day is added', () {
      record(way(60, 120));
      final day = import([way(0, 240)]);
      expect(counts(day), (1, 0, 0));
      expect(saved(), [(0, 59), (60, 120), (120, 240)]);
      expect(db.finishedSessions().where((s) => !s.imported).single.name, 'Mine');
      expect(counts(import([way(0, 240)])), (0, 0, 1));
      db.undoImport(added: day.added, replaced: day.replaced);
      expect(saved(), [(60, 120)]);
    });

    test('two halves that overlap keep each moment once', () {
      expect(counts(import([way(0, 120), way(90, 240)])), (1, 0, 0));
      expect(saved(), [(0, 120), (120, 240)]);
      expect(counts(import([way(0, 240)])), (0, 0, 1));
    });

    test('friends on the same day are no doubles', () {
      expect(counts(import([way(0, 240), way(10, 230, aside: 120)])), (1, 0, 0));
      expect(saved().length, 2);
    });
  });

  test('a big import is quick', () {
    final files = <String, List<int>>{
      for (var d = 0; d < 26; d++)
        'day $d.gpx': gpx(way(d * 1440, d * 1440 + 420, every: 3, rich: true)),
    };
    final all = file('all.zip', zip(files));
    final megabytes = files.values.fold(0, (sum, b) => sum + b.length) / 1e6;
    for (final expected in [(26, 0, 0), (0, 0, 26)]) {
      final watch = Stopwatch()..start();
      expect(counts(importFiles(db, [all])), expected);
      printOnFailure('${megabytes.round()} MB');
      // ignore: avoid_print
      print('$expected: ${megabytes.toStringAsFixed(1)} MB in ${watch.elapsedMilliseconds} ms');
    }
  });
}
