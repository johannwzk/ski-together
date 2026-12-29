import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'database.dart';
import 'same_recording.dart';

/// A chosen file. [name] is what the person knows it by.
typedef ImportFile = ({String name, String path});

/// Points this far apart belong to different days.
const _nextDayGap = Duration(hours: 6);

/// More than this is no track, and unpacking it could end the app.
const _maxBytes = 300 * 1024 * 1024;

/// What one import did, with what it takes to undo it.
class ImportOutcome {
  const ImportOutcome({required this.result, required this.added, required this.replaced});

  final ImportResult result;

  /// Ids of the new sessions, and of older ones that gave way to them.
  final List<String> added, replaced;
}

/// Reads all GPX files among [files], whatever they are called, also inside zip archives.
ImportOutcome importFiles(
  AppDb db,
  List<ImportFile> files, {
  void Function(ImportProgress progress)? onProgress,
}) {
  final failed = <String>[];
  final open = <InputFileStream>[];
  try {
    final sources = [for (final file in files) ..._sourcesOf(file, open, failed)];
    final import = _Import(db, failed);
    for (final (i, source) in sources.indexed) {
      onProgress?.call((done: i, total: sources.length));
      import.read(source.name, source.read);
    }
    onProgress?.call((done: sources.length, total: sources.length));
    return import.outcome;
  } finally {
    for (final input in open) {
      input.closeSync();
    }
  }
}

/// Like [importFiles], without holding up the screen.
Future<ImportOutcome> importOffThread(
  String dbPath,
  List<ImportFile> files,
  void Function(ImportProgress progress) onProgress,
) async {
  final port = ReceivePort();
  port.listen((p) => onProgress(p as ImportProgress));
  try {
    return await _runImport(dbPath, files, port.sendPort);
  } finally {
    port.close();
  }
}

// On its own, so that nothing but its arguments travels to the other isolate.
Future<ImportOutcome> _runImport(String dbPath, List<ImportFile> files, SendPort progress) =>
    Isolate.run(() {
      final db = AppDb.open(dbPath);
      try {
        db.dropReplaced();
        return importFiles(db, files, onProgress: progress.send);
      } finally {
        db.close();
      }
    });

typedef _Source = ({String name, Uint8List Function() read});

/// The files in a zip, or the file itself. Nothing is unpacked before its turn comes.
List<_Source> _sourcesOf(ImportFile file, List<InputFileStream> open, List<String> failed) {
  try {
    final head = File(file.path).openSync();
    final Uint8List start;
    try {
      start = head.readSync(4);
    } finally {
      head.closeSync();
    }
    if (!_isZip(start)) {
      return [(name: file.name, read: () => _checked(File(file.path)))];
    }
    final input = InputFileStream(file.path);
    open.add(input);
    return _entriesOf(_whole(ZipDecoder().decodeStream(input)));
  } catch (_) {
    failed.add(file.name);
    return const [];
  }
}

Uint8List _checked(File file) =>
    file.lengthSync() > _maxBytes ? throw const FormatException('Too big') : file.readAsBytesSync();

/// A zip that was cut off reads like an empty one.
Archive _whole(Archive archive) =>
    archive.isEmpty ? throw const FormatException('Nothing in it') : archive;

List<_Source> _entriesOf(Archive archive) => [
  for (final entry in archive)
    // Hidden files and __MACOSX hold no tracks, only what the computer noted about them.
    if (entry.isFile &&
        !p.basename(entry.name).startsWith('.') &&
        !entry.name.startsWith('__MACOSX/'))
      (
        name: p.basename(entry.name),
        read: () {
          if (entry.size > _maxBytes) throw const FormatException('Too big');
          final bytes = entry.content;
          entry.clear();
          return bytes;
        },
      ),
];

bool _isZip(List<int> b) => b.length >= 4 && b[0] == 0x50 && b[1] == 0x4b && b[2] == 3 && b[3] == 4;

class _Import {
  _Import(this.db, this.failed);

  final AppDb db;
  final List<String> failed;

  /// New sessions by their id, longer when they took the place of older ones.
  final _added = <String, ({DateTime day, bool longer})>{};
  final _replaced = <String>[];
  int _duplicates = 0;

  int _days({required bool longer}) => {
    for (final s in _added.values)
      if (s.longer == longer) s.day,
  }.length;

  ImportOutcome get outcome => ImportOutcome(
    result: ImportResult(
      imported: _days(longer: false),
      extended: _days(longer: true),
      duplicates: _duplicates,
      failed: failed,
    ),
    added: _added.keys.toList(),
    replaced: _replaced,
  );

  void read(String name, Uint8List Function() bytes, {int depth = 0}) {
    try {
      final b = bytes();
      if (_isZip(b) && depth < 3) {
        for (final inner in _entriesOf(_whole(ZipDecoder().decodeBytes(b)))) {
          read(inner.name, inner.read, depth: depth + 1);
        }
        return;
      }
      if (b.length > 2 && b[0] == 0x1f && b[1] == 0x8b && depth < 3) {
        return read(
          p.basenameWithoutExtension(name),
          () => Uint8List.fromList(gzip.decode(b)),
          depth: depth + 1,
        );
      }
      final sessions = sessionsOf(parseGpx(_text(b)), _title(name));
      if (sessions.isEmpty) throw const FormatException('No track');
      for (final s in sessions) {
        _store(s.name!, s.points);
      }
    } catch (_) {
      failed.add(name);
    }
  }

  /// Keeps each moment once: what is already there is left out, and an older import gives way to
  /// a longer or better one. What this phone recorded itself always stays.
  void _store(String name, List<TrackPoint> points) {
    final same = [
      for (final row in db.finishedBetween(points.first.time, points.last.time))
        if (db.points(row.key) case final known
            when known.isNotEmpty && sameRecording(known, points))
          (row: row, points: known),
    ];
    var parts = [points];
    void leaveOut(List<TrackPoint> known) =>
        parts = [for (final part in parts) ...missingIn(known, part)];

    for (final s in same) {
      if (!s.row.imported) leaveOut(s.points);
    }
    final within = <({SessionRow row, List<TrackPoint> points})>[];
    for (final s in same) {
      if (!s.row.imported) continue;
      missingIn(points, s.points).isEmpty ? within.add(s) : leaveOut(s.points);
    }
    // Older imports that lie within this one give way together, if that brings anything new.
    double detail(Iterable<List<TrackPoint>> all) => all.fold(0, (sum, p) => sum + detailOf(p));
    final whole = parts;
    for (final s in within) {
      leaveOut(s.points);
    }
    final givingWay = <SessionRow>[];
    if (within.isNotEmpty &&
        (parts.isNotEmpty || detail(whole) > 1.5 * detail(within.map((s) => s.points)))) {
      parts = whole;
      givingWay.addAll(within.map((s) => s.row));
    }
    if (parts.isEmpty) {
      _duplicates++;
      return;
    }

    final older = [
      for (final row in givingWay)
        if (!_added.containsKey(row.id)) row,
    ];
    final longer = givingWay.any((row) => _added[row.id]?.longer ?? true);
    final ids = db.addFinishedSessions(
      // The person knows the day by the name it has.
      older.firstOrNull?.name ?? name,
      parts,
      insteadOf: [for (final row in givingWay) row.id],
    );
    for (final row in givingWay) {
      if (_added.remove(row.id) != null) _duplicates++;
    }
    _replaced.addAll([for (final row in older) row.id]);
    for (final (i, id) in ids.indexed) {
      final t = parts[i].first.time.toLocal();
      _added[id] = (day: DateTime(t.year, t.month, t.day), longer: longer);
    }
  }
}

/// Some programs write UTF-16, a byte order mark or stray bytes.
String _text(Uint8List b) {
  if (b.length >= 2 && (b[0] == 0xff && b[1] == 0xfe || b[0] == 0xfe && b[1] == 0xff)) {
    final endian = b[0] == 0xff ? Endian.little : Endian.big;
    final data = ByteData.sublistView(b);
    return String.fromCharCodes([
      for (var i = 2; i + 1 < b.length; i += 2) data.getUint16(i, endian),
    ]);
  }
  return utf8.decode(b, allowMalformed: true).replaceFirst('\uFEFF', '');
}

/// "Monday" for "Monday.gpx" as well as for "Monday.gpx (1).xml".
String _title(String file) {
  final at = file.toLowerCase().indexOf('.gpx');
  return at > 0 ? file.substring(0, at) : p.basenameWithoutExtension(file);
}

/// Brings points into order and makes one session of each day.
List<GpxTrack> sessionsOf(List<GpxTrack> tracks, String fallbackName) {
  final sorted = tracks.where((t) => t.points.isNotEmpty).toList()
    ..sort((a, b) => _start(a).compareTo(_start(b)));
  final result = <GpxTrack>[];
  for (final track in sorted) {
    final name = track.name?.trim() ?? '';
    for (final p in _inOrder(track.points)) {
      final last = result.lastOrNull?.points.last.time;
      if (last == null || p.time.difference(last) >= _nextDayGap) {
        result.add(GpxTrack(name: name.isEmpty ? fallbackName : name, points: [p]));
      } else if (p.time.isAfter(last)) {
        result.last.points.add(p);
      }
    }
  }
  // A single point is a waypoint or a wrong clock.
  return result.where((s) => s.points.length > 1).toList();
}

DateTime _start(GpxTrack track) =>
    track.points.map((p) => p.time).reduce((a, b) => b.isBefore(a) ? b : a);

List<TrackPoint> _inOrder(List<TrackPoint> points) {
  for (var i = 1; i < points.length; i++) {
    if (points[i].time.isBefore(points[i - 1].time)) {
      return [...points]..sort((a, b) => a.time.compareTo(b.time));
    }
  }
  return points;
}
