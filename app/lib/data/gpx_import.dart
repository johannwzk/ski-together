import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'backup.dart';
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
  const ImportOutcome({
    required this.result,
    required this.added,
    required this.replaced,
    this.fromBin = const [],
    this.extras,
  });

  final ImportResult result;

  /// Ids of the new sessions, and of older ones that gave way to them.
  final List<String> added, replaced;

  /// Deleted days that were in the backup too, and so came back.
  final List<String> fromBin;

  /// From a backup, when there was one among the files.
  final BackupExtras? extras;
}

/// Reads all backups and GPX files among [files], whatever they are called, also inside zips.
/// Whatever is on the phone already stays.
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
      final backup = source.unpack;
      if (backup == null) {
        import.read(source.name, source.read);
      } else {
        import.readBackup(
          source.name,
          backup,
          // A backup alone counts its days.
          sources.length == 1 ? onProgress : null,
        );
      }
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

/// A file to read, or a backup to [unpack] into another file.
typedef _Source = ({String name, Uint8List Function() read, void Function(String path)? unpack});

/// The files in a zip, or the file itself. Nothing is unpacked before its turn comes.
List<_Source> _sourcesOf(ImportFile file, List<InputFileStream> open, List<String> failed) {
  try {
    final head = File(file.path).openSync();
    final Uint8List start;
    try {
      start = head.readSync(16);
    } finally {
      head.closeSync();
    }
    if (_isDatabase(start)) {
      return [
        (name: file.name, read: () => Uint8List(0), unpack: (to) => File(file.path).copySync(to)),
      ];
    }
    if (!_isZip(start)) {
      return [(name: file.name, read: () => _checked(File(file.path)), unpack: null)];
    }
    final input = InputFileStream(file.path);
    open.add(input);
    final archive = _whole(ZipDecoder().decodeStream(input));
    if (archive.find(backupEntry) case final entry?) {
      return [(name: file.name, read: () => Uint8List(0), unpack: (to) => _unpack(entry, to))];
    }
    return _entriesOf(archive);
  } catch (_) {
    failed.add(file.name);
    return const [];
  }
}

/// Piece by piece, however big it is.
void _unpack(ArchiveFile entry, String path) {
  final out = OutputFileStream(path);
  try {
    entry.writeContent(out);
  } finally {
    out.closeSync();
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
        unpack: null,
      ),
];

/// Some file managers unpack a zip on their own, and leave the database of a backup.
bool _isDatabase(List<int> b) => ascii.decode(b, allowInvalid: true).startsWith('SQLite format 3');

bool _isZip(List<int> b) => b.length >= 4 && b[0] == 0x50 && b[1] == 0x4b && b[2] == 3 && b[3] == 4;

class _Import {
  _Import(this.db, this.failed);

  final AppDb db;
  final List<String> failed;

  /// New sessions by their id, longer when they took the place of older ones.
  final _added = <String, ({DateTime day, bool longer})>{};
  final _replaced = <String>[];
  final _fromBin = <String, DateTime>{};
  int _duplicates = 0;
  bool _tooNew = false;
  BackupExtras? _extras;

  int _days({required bool longer}) => {
    for (final s in _added.values)
      if (s.longer == longer) s.day,
    if (!longer) ..._fromBin.values,
  }.length;

  ImportOutcome get outcome => ImportOutcome(
    result: ImportResult(
      imported: _days(longer: false),
      extended: _days(longer: true),
      duplicates: _duplicates,
      failed: failed,
      tooNew: _tooNew,
    ),
    extras: _extras,
    added: _added.keys.toList(),
    replaced: _replaced,
    fromBin: _fromBin.keys.toList(),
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

  void readBackup(
    String name,
    void Function(String path) unpack,
    void Function(ImportProgress progress)? onProgress,
  ) {
    final folder = Directory.systemTemp.createTempSync('restore');
    try {
      final path = p.join(folder.path, backupEntry);
      unpack(path);
      final backup = AppDb.open(path, copy: true);
      try {
        if (backup.isNewer) {
          _tooNew = true;
          return;
        }
        final days = backup.finishedSessions();
        _extras ??= BackupExtras.of(backup);
        for (final (i, day) in days.indexed) {
          onProgress?.call((done: i, total: days.length));
          _restore(backup, day);
        }
        onProgress?.call((done: days.length, total: days.length));
      } finally {
        backup.close();
      }
    } catch (_) {
      failed.add(name);
    } finally {
      folder.deleteSync(recursive: true);
    }
  }

  void _restore(AppDb backup, SessionRow day) {
    // The same recording, maybe cut or renamed here since.
    if (db.session(day.id)?.state == SessionState.finished) {
      db.fillNotesFrom(backup.path, day.key, day.id);
      _duplicates++;
      return;
    }
    // Added anew, it would be there twice once the deleted one comes back.
    if (db.takeFromBin(day.id) case final own?) {
      db.fillNotesFrom(backup.path, day.key, day.id);
      final t = own.start.toLocal();
      _fromBin[day.id] = DateTime(t.year, t.month, t.day);
      return;
    }
    final track = backup.wholeTrack(day.key);
    if (track.isEmpty) return;
    _store(day.name, track, from: (backup: backup, day: day));
  }

  /// Keeps each moment once: what is already there is left out, and an older import gives way to
  /// a longer or better one. What this phone recorded itself, or the person has edited, always stays.
  ///
  /// A day [from] a backup comes with everything known about it.
  void _store(String name, List<TrackPoint> points, {({AppDb backup, SessionRow day})? from}) {
    final same = [
      for (final row in db.finishedBetween(points.first.time, points.last.time))
        if (db.wholeTrack(row.key) case final known
            when known.isNotEmpty && sameRecording(known, points))
          (row: row, points: known),
    ];
    var parts = [points];
    void leaveOut(List<TrackPoint> known) =>
        parts = [for (final part in parts) ...missingIn(known, part)];

    for (final s in same) {
      if (_stays(s.row)) leaveOut(s.points);
    }
    final within = <({SessionRow row, List<TrackPoint> points})>[];
    for (final s in same) {
      if (_stays(s.row)) continue;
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
    final complete = identical(parts.firstOrNull, points);
    if (from != null && !complete) {
      // What was cut off there is not brought back as a part.
      final shown = {for (final p in from.backup.points(from.day.key)) p.time};
      parts = [
        for (final part in parts)
          if (part.where((p) => shown.contains(p.time)).toList() case final rest
              when rest.length > 1)
            rest,
      ];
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
    final insteadOf = [for (final row in givingWay) row.id];
    // The person knows the day by the name it has.
    final known = older.firstOrNull?.name ?? name;
    final List<String> ids;
    if (from != null && complete) {
      ids = [db.copySessionFrom(from.backup.path, from.day.key, insteadOf: insteadOf)];
      if (known != name) db.renameSession(ids.single, known);
    } else {
      ids = db.addFinishedSessions(
        known,
        parts,
        insteadOf: insteadOf,
        imported: from?.day.imported ?? true,
      );
    }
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

/// Recorded here or changed by hand: worth more than any file.
bool _stays(SessionRow row) => !row.imported || row.edited;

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
