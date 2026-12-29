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

  @override
  Future<ImportResult?> importGpx() async {
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) return null;
    final files = <NamedBytes>[];
    final unreadable = <String>[];
    for (final file in picked) {
      try {
        files.add((name: file.name, bytes: await file.readAsBytes()));
      } catch (_) {
        unreadable.add(file.name);
      }
    }
    final result = await _import(db.path, files);
    unawaited(refresh());
    return ImportResult(
      imported: result.imported,
      duplicates: result.duplicates,
      failed: [...unreadable, ...result.failed],
    );
  }

  static Future<ImportResult> _import(String path, List<NamedBytes> files) => Isolate.run(() {
    final db = AppDb.open(path);
    try {
      return importFiles(db, files);
    } finally {
      db.close();
    }
  });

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
