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
import 'database.dart';
import 'gpx_import.dart';

class DbSessionStore implements SessionStore {
  DbSessionStore({required this.db, required this.analyzer, this.onLiftRides}) {
    db.dropReplaced();
    _reload();
  }

  final AppDb db;
  final SessionAnalyzer analyzer;

  /// Called after own lift rides may have changed.
  final void Function()? onLiftRides;

  final _sessions = ValueNotifier<List<SessionSummary>>(const []);
  Future<void>? _updating;
  bool _again = false;

  @override
  ValueListenable<List<SessionSummary>> get sessions => _sessions;

  @override
  double get pace => learnPace(db.recentRunPaces());

  void _reload() => _sessions.value = [for (final r in db.finishedSessions()) _summary(r)];

  static SessionSummary _summary(SessionRow r) => SessionSummary(
    id: r.id,
    name: r.name,
    start: r.start,
    end: r.end,
    stats: r.stats ?? const TrackStats(),
    areaName: r.areaName,
    imported: r.imported,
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
    return SessionDetail(summary: _summary(row), points: points, segments: db.segments(row.key));
  }

  @override
  Future<Map<String, List<Segment>>> segmentsOf(List<String> ids) => _readSegments(db.path, ids);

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
  Future<void> delete(String id) async {
    db.deleteSession(id);
    _reload();
    onLiftRides?.call();
  }

  Future<void> _lastImport = Future.value();

  @override
  Future<GpxImport?> importGpx() async {
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) return null;
    final progress = ValueNotifier<ImportProgress?>(null);
    // One after the other: both could bring the same day.
    final outcome = _lastImport.then((_) => _importPicked(picked, progress));
    _lastImport = outcome.then((_) {}, onError: (_) {});
    return GpxImport(
      progress: progress,
      result: outcome.then((o) => o.result),
      undo: () async {
        final done = await outcome;
        db.undoImport(added: done.added, replaced: done.replaced);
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
        ),
        added: outcome.added,
        replaced: outcome.replaced,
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
    final safe = row.name.replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '_').trim();
    final file = p.join(folder.path, '${safe.isEmpty ? 'session' : safe}.gpx');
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
