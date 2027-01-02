import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'analysis.dart';
import 'backup.dart';
import 'database.dart';
import 'gpx_import.dart';
import 'photo_picker.dart';

class DbSessionStore implements SessionStore {
  DbSessionStore({
    required this.db,
    required this.analyzer,
    this.settings,
    this.onLiftRides,
    this.onExtras,
  }) {
    settings?.addListener(() {
      if (_join != _joins) _reload();
    });
    db.dropReplaced();
    _reload();
  }

  final AppDb db;
  final SessionAnalyzer analyzer;
  final ValueListenable<AppSettings>? settings;

  /// Called after own lift rides may have changed.
  final void Function()? onLiftRides;

  /// Takes over the settings of a backup, and returns what undoes that.
  final Future<void> Function() Function(BackupExtras extras, {required bool firstDays})? onExtras;

  final _sessions = ValueNotifier<List<SessionSummary>>(const []);
  final _deleted = ValueNotifier<List<DeletedDay>>(const []);
  Future<void>? _updating;
  bool _again = false;

  /// Whether short breaks count as skiing: now, and in what [sessions] shows.
  bool get _joins => settings?.value.joinShortBreaks ?? false;
  bool _join = false;

  @override
  ValueListenable<List<SessionSummary>> get sessions => _sessions;

  @override
  ValueListenable<List<DeletedDay>> get deleted => _deleted;

  @override
  double get pace => learnPace(db.recentRunPaces());

  void _reload() {
    final photos = db.photoIds();
    _join = _joins;
    _sessions.value = [for (final r in db.finishedSessions()) _summary(r, photos[r.key])];
    final deleted = db.deletedSessions();
    if (deleted.isEmpty && _deleted.value.isEmpty) return;
    _deleted.value = [for (final (r, at) in deleted) (day: _summary(r, photos[r.key]), at: at)];
  }

  SessionSummary _summary(SessionRow r, List<int>? photos) => SessionSummary(
    id: r.id,
    name: r.name,
    start: r.start,
    end: r.end,
    stats: (_joins ? r.stats?.withoutShortBreaks : r.stats) ?? const TrackStats(),
    areaName: r.areaName,
    imported: r.imported,
    note: r.note,
    photos: photos ?? const [],
  );

  /// Shows what is stored and computes in the background whatever is missing.
  Future<void> refresh() {
    _reload();
    _again = true;
    return _updating ??= _updateAll().whenComplete(() => _updating = null);
  }

  Future<void> _updateAll() async {
    while (_again) {
      _again = false;
      for (final session in db.finishedSessions()) {
        try {
          if (!await analyzer.update(session)) continue;
        } catch (e, s) {
          // One odd session must not keep the others from being computed.
          debugPrint('Analysis failed: $e\n$s');
          continue;
        }
        _reload();
        onLiftRides?.call();
      }
    }
  }

  @override
  Future<SessionDetail?> load(String id) async {
    var row = db.session(id);
    if (row == null || row.state != SessionState.finished) return null;
    if (row.stats == null) {
      await refresh();
      row = db.session(id);
      if (row == null) return null;
    }
    final points = await db.pointsOffThread(row.key);
    return SessionDetail(
      summary: _summary(row, db.photoIds()[row.key]),
      points: points,
      segments: _shown(db.segments(row.key)),
      heights: await analyzer.maps.heights(cellsAlong(points)),
    );
  }

  @override
  Future<Map<String, List<Segment>>> segmentsOf(List<String> ids) async => {
    for (final MapEntry(:key, :value) in (await _readSegments(db.path, ids)).entries)
      key: _shown(value),
  };

  List<Segment> _shown(List<Segment> segments) => _joins ? joinShortBreaks(segments) : segments;

  static Future<Map<String, List<Segment>>> _readSegments(String path, List<String> ids) =>
      Isolate.run(() {
        final db = AppDb.open(path);
        try {
          return {
            for (final id in ids)
              if (db.session(id) case final row?) id: db.segments(row.key),
          };
        } finally {
          db.close();
        }
      });

  @override
  Future<void> rename(String id, String name) async {
    db.renameSession(id, name);
    _reload();
  }

  @override
  Future<Undo?> delete(String id) async {
    db.hideSession(id);
    _reload();
    onLiftRides?.call();
    return () => _undo(replaced: [id]);
  }

  @override
  Future<void> bringBack(String id) => _undo(replaced: [id]);

  @override
  Future<void> deleteForGood(String id) async {
    db.deleteSession(id);
    _reload();
  }

  @override
  Future<Undo?> cut(String id, DateTime from, DateTime to) async {
    final before = db.session(id);
    if (before == null || !await _cut(id, from, to)) return null;
    return () => _cut(id, before.start, before.end);
  }

  Future<bool> _cut(String id, DateTime from, DateTime to) async {
    final done = await _cutOffThread(db, id, from, to);
    if (done) await _showChanged([id]);
    return done;
  }

  @override
  Future<Undo?> split(String id, DateTime at) async {
    final parts = await _splitOffThread(db, id, at);
    if (parts == null) return null;
    await _showChanged(parts);
    return () => _undo(added: parts, replaced: [id]);
  }

  @override
  Future<Undo?> join(String id, String other) async {
    final joined = await _joinOffThread(db, id, other);
    if (joined == null) return null;
    await _showChanged([joined]);
    return () => _undo(added: [joined], replaced: [id, other]);
  }

  // On their own, so that nothing but the arguments travels to the other isolate.
  static Future<bool> _cutOffThread(AppDb db, String id, DateTime from, DateTime to) =>
      db.offThread((db) => db.cut(id, from, to));
  static Future<List<String>?> _splitOffThread(AppDb db, String id, DateTime at) =>
      db.offThread((db) => db.split(id, at));
  static Future<String?> _joinOffThread(AppDb db, String id, String other) =>
      db.offThread((db) => db.join(id, other));
  static Future<List<TrackPoint>> _wholeOffThread(AppDb db, int key) =>
      db.offThread((db) => db.wholeTrack(key));

  Future<void> _undo({List<String> added = const [], required List<String> replaced}) async {
    db.undoChange(added: added, replaced: replaced);
    unawaited(refresh());
    onLiftRides?.call();
  }

  /// Computes the numbers of these days at once. What needs the network follows by itself.
  Future<void> _showChanged(List<String> ids) async {
    for (final id in ids) {
      try {
        await analyzer.updateNow(db.session(id)!);
      } catch (e, s) {
        debugPrint('Analysis failed: $e\n$s');
      }
    }
    unawaited(refresh());
    onLiftRides?.call();
  }

  @override
  Future<void> setNote(String id, String note) async {
    db.setNote(id, note);
    _reload();
  }

  @override
  Future<void> addPhotos(String id) async {
    final photos = await pickPhotos();
    if (photos.isEmpty) return;
    db.addPhotos(id, photos);
    _reload();
  }

  @override
  Future<Uint8List?> photo(int photo) async => db.photo(photo);

  @override
  Future<Undo?> deletePhoto(int photo) async {
    final bringBack = db.removePhoto(photo);
    if (bringBack == null) return null;
    _reload();
    return () async {
      bringBack();
      _reload();
    };
  }

  @override
  Future<List<TrackPoint>> wholeTrack(String id) async {
    final row = db.session(id);
    return row == null ? const [] : _wholeOffThread(db, row.key);
  }

  Future<void> _lastImport = Future.value();

  @override
  Future<GpxImport?> importGpx() async {
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) return null;
    final progress = ValueNotifier<ImportProgress?>(null);
    // One after the other: both could bring the same day.
    Future<void> Function()? undoExtras;
    final outcome = _lastImport.then((_) async {
      final firstDays = _sessions.value.isEmpty;
      final done = await _importPicked(picked, progress);
      if (done.extras case final extras?) {
        undoExtras = onExtras?.call(extras, firstDays: firstDays);
      }
      return done;
    });
    _lastImport = outcome.then((_) {}, onError: (_) {});
    return GpxImport(
      progress: progress,
      result: outcome.then((o) => o.result),
      undo: () async {
        final done = await outcome;
        await undoExtras?.call();
        db.undoChange(added: done.added, replaced: done.replaced);
        done.fromBin.forEach(db.hideSession);
        _reload();
        onLiftRides?.call();
      },
    );
  }

  Future<ImportOutcome> _importPicked(
    List<PlatformFile> picked,
    ValueNotifier<ImportProgress?> progress,
  ) async {
    final folder = Directory(p.join((await getTemporaryDirectory()).path, 'import'));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    try {
      final files = <ImportFile>[];
      final unreadable = <String>[];
      for (final (i, file) in picked.indexed) {
        try {
          // Android gives no path. Copying keeps a big archive out of memory.
          final path = file.path ?? p.join(folder.path, '$i');
          if (file.path == null) {
            await file.readAsByteStream().cast<List<int>>().pipe(File(path).openWrite());
          }
          files.add((name: file.name, path: path));
        } catch (_) {
          unreadable.add(file.name);
        }
      }
      final outcome = await importOffThread(db.path, files, (p) => progress.value = p);
      return ImportOutcome(
        result: ImportResult(
          imported: outcome.result.imported,
          extended: outcome.result.extended,
          duplicates: outcome.result.duplicates,
          failed: [...unreadable, ...outcome.result.failed],
          tooNew: outcome.result.tooNew,
        ),
        extras: outcome.extras,
        added: outcome.added,
        replaced: outcome.replaced,
        fromBin: outcome.fromBin,
      );
    } finally {
      unawaited(refresh());
      unawaited(folder.delete(recursive: true).then((_) {}, onError: (_) {}));
    }
  }

  @override
  Future<void> shareGpx(String id) async {
    final row = db.session(id);
    if (row == null) return;
    final folder = Directory(p.join((await getTemporaryDirectory()).path, 'gpx'));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    final file = p.join(folder.path, '${fileNameOf(row.name)}.gpx');
    await _export(db.path, row.key, row.name, file);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file, mimeType: 'application/gpx+xml')]),
    );
  }

  static Future<void> _export(String path, int key, String name, String file) => Isolate.run(() {
    final db = AppDb.open(path);
    try {
      File(file).writeAsStringSync(writeGpx(name, db.points(key)));
    } finally {
      db.close();
    }
  });
}
