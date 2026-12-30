import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'database.dart';
import 'json_codec.dart';
import 'settings_store.dart';

/// The database in the zip that a backup is. Reading it back: `gpx_import.dart`.
const backupEntry = 'ski-together.db';

/// What goes into a backup besides the days.
const _settings = 'settings', _routes = 'routes';

const _lastSaved = 'lastBackup';

/// Writes backups and exports, and lets the person choose where they go.
class FileBackup implements Backup {
  FileBackup(this._db) : _saved = ValueNotifier(_when(_db.getJson(_lastSaved)));

  final AppDb _db;
  final ValueNotifier<DateTime?> _saved;

  static DateTime? _when(Object? ms) => ms is int ? utc(ms) : null;

  @override
  ValueListenable<DateTime?> get lastSaved => _saved;

  @override
  Future<bool> save() async {
    final now = DateTime.now();
    final saved = await _saveAs('ski-together-backup-${dayStamp(now)}.zip', writeBackup);
    if (saved) {
      _db.putJson(_lastSaved, now.millisecondsSinceEpoch);
      _saved.value = now.toUtc();
    }
    return saved;
  }

  @override
  Future<bool> saveGpx() =>
      _saveAs('ski-together-gpx-${dayStamp(DateTime.now())}.zip', writeAllGpx);

  /// The file is complete before the person is asked where to keep it.
  Future<bool> _saveAs(String name, void Function(String dbPath, String file) write) async {
    final folder = Directory(p.join((await getTemporaryDirectory()).path, 'backup'));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    final file = p.join(folder.path, name);
    await _offThread(write, _db.path, file);
    if (!FilePicker.supportsSaveFileFromStream) {
      final result = await SharePlus.instance.share(
        ShareParams(files: [XFile(file, mimeType: 'application/zip')]),
      );
      return result.status != ShareResultStatus.dismissed;
    }
    try {
      final place = await FilePicker.saveFileFromStream(
        fileName: name,
        mimeType: 'application/zip',
        data: File(file).openRead().map(Uint8List.fromList),
      );
      return place != null;
    } finally {
      folder.deleteSync(recursive: true);
    }
  }

  static Future<void> _offThread(
    void Function(String dbPath, String file) write,
    String dbPath,
    String file,
  ) => Isolate.run(() => write(dbPath, file));
}

/// "2026-12-29", in the time of the phone.
String dayStamp(DateTime t) {
  final local = t.toLocal();
  String two(int n) => '$n'.padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// Writes all days, the settings and the planned routes to a zip called [file].
void writeBackup(String dbPath, String file) {
  final copy = '$file.db';
  final db = AppDb.open(dbPath);
  try {
    db.copyDaysTo(
      copy,
      values: {
        // The person keeps this file, so their name may come along.
        if (db.getJson(_settings) case final Json j) _settings: {...j, ...?personOf(db)},
        if (db.getJson(_routes) case final Json j) _routes: j,
      },
    );
  } finally {
    db.close();
  }
  final zip = ZipFileEncoder()..create(file);
  try {
    // Level 1: hardly bigger, and many times faster.
    zip.addFileSync(File(copy), backupEntry, 1);
  } finally {
    zip.closeSync();
    File(copy).deleteSync();
  }
}

/// Writes a zip with one GPX file for each day.
void writeAllGpx(String dbPath, String file) {
  final db = AppDb.open(dbPath);
  final zip = ZipFileEncoder()..create(file);
  final names = <String>{};
  try {
    for (final day in db.finishedSessions().reversed) {
      final name = '${dayStamp(day.start)} ${fileNameOf(day.name)}';
      var unique = name;
      for (var i = 2; !names.add(unique.toLowerCase()); i++) {
        unique = '$name $i';
      }
      zip.addArchiveFile(ArchiveFile.string('$unique.gpx', writeGpx(day.name, db.points(day.key))));
    }
  } finally {
    zip.closeSync();
    db.close();
  }
}

/// [name] without what file systems do not like.
String fileNameOf(String name) {
  final safe = name.replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '_').trim();
  return safe.isEmpty ? 'session' : safe;
}

/// What a backup holds besides the days, as it was stored.
///
/// The days themselves are read back in `gpx_import.dart`.
class BackupExtras {
  const BackupExtras({this.settings, this.routes});

  BackupExtras.of(AppDb backup)
    : settings = backup.getJson(_settings) as Json?,
      routes = backup.getJson(_routes) as Json?;

  final Json? settings;
  final Json? routes;

  /// Adds the planned routes, the own places and, on a phone with its [firstDays], takes over the settings.
  /// Returns what undoes that.
  Future<void> Function() takeOver(
    SettingsStore settingsStore,
    RouteStore routeStore, {
    required bool firstDays,
  }) {
    final before = settingsStore.settings.value;
    AppSettings? now;
    if (settings case final j? when firstDays) {
      final old = settingsFromJson(j);
      now = old.copyWith(
        // Typed on this phone a moment ago.
        name: before.name.isEmpty ? null : before.name,
        lastServer: before.lastServer.isEmpty ? null : before.lastServer,
        onboardingDone: before.onboardingDone,
        pisteAsked: before.pisteAsked || old.pisteAsked,
        // Each phone has its own permissions.
        refused: before.refused,
      );
      settingsStore.update(now);
    }

    final kept = routes == null ? const RouteBook() : RouteBook.fromJson(routes!);
    final book = routeStore.book.value;
    final known = {for (final r in book.saved) _id(r)};
    final added = [
      for (final r in kept.saved)
        if (known.add(_id(r))) r,
    ];
    final places = kept.places.toSet().difference(book.places.toSet());
    if (added.isNotEmpty || places.isNotEmpty) {
      routeStore.update(
        book.keep([...book.saved, ...added]..sort((a, b) => b.setAt.compareTo(a.setAt))).mark([
          ...book.places,
          ...places,
        ]),
      );
    }

    return () async {
      if (identical(settingsStore.settings.value, now)) await settingsStore.update(before);
      if (added.isEmpty && places.isEmpty) return;
      final gone = added.map(_id).toSet(), book = routeStore.book.value;
      await routeStore.update(
        book
            .keep([
              for (final r in book.saved)
                if (!gone.contains(_id(r))) r,
            ])
            .mark([
              for (final p in book.places)
                if (!places.contains(p)) p,
            ]),
      );
    };
  }

  static (String, DateTime) _id(SharedRoute r) => (r.name, r.setAt);
}
