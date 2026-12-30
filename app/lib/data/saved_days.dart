import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'database.dart';
import 'json_codec.dart';

/// Android saves nothing at all of an app that has more than 25 MB. The rest is for the frame
/// that it puts around each file.
const _mostBytes = 20 * 1024 * 1024;
const _frame = 2048;

/// The folder that Android's own backup takes along, see `res/xml/data_extraction_rules.xml`:
/// each finished day in a small file, the settings and the routes. No photos, no maps, and
/// nothing about a group.
///
/// Somebody who gets a new phone finds the folder there, but no database, and the days are read
/// back from it.
class SavedDays {
  SavedDays(this._db);

  final AppDb _db;
  Timer? _soon;
  Future<void>? _writing;
  bool _again = false;

  /// Something has changed. Not written at once, as more may follow.
  void changed() => _soon ??= Timer(const Duration(seconds: 5), save);

  Future<void> save() {
    _soon?.cancel();
    _soon = null;
    _again = true;
    return _writing ??= _write().whenComplete(() => _writing = null);
  }

  Future<void> _write() async {
    while (_again) {
      _again = false;
      await saveDaysOffThread(_db.path);
    }
  }

  /// Brings back the days of another phone, if there are any. Calls [onDay] after each.
  Future<void> restore(void Function() onDay) async {
    if (!_isForeign(_db)) return;
    final port = ReceivePort()..listen((_) => onDay());
    try {
      await _restoreOffThread(_db.path, port.sendPort);
    } catch (e) {
      // The next start goes on where this one stopped.
      debugPrint('Days not restored: $e');
    } finally {
      port.close();
    }
  }

  static Future<void> _restoreOffThread(String dbPath, SendPort days) => Isolate.run(() {
    final db = AppDb.open(dbPath);
    try {
      restoreDays(db, onDay: () => days.send(null));
    } finally {
      db.close();
    }
  });
}

/// Never throws: a day that is not in Android's backup must not disturb anything else.
Future<void> saveDaysOffThread(String dbPath) async {
  try {
    await Isolate.run(() {
      final db = AppDb.open(dbPath);
      try {
        db.wipeMoved();
        saveDays(db);
      } finally {
        db.close();
      }
    });
  } catch (e) {
    debugPrint('Days not saved: $e');
  }
}

String savedDaysFolder(String dbPath) => p.join(p.dirname(dbPath), 'saved');

File _about(AppDb db) => File(p.join(savedDaysFolder(db.path), 'app.json'));

/// The settings beside the days, null when there are none.
Json? _readAbout(AppDb db) {
  try {
    return jsonDecode(_about(db).readAsStringSync()) as Json;
  } on PathNotFoundException {
    return null;
  } catch (_) {
    return const {'owner': ''};
  }
}

/// Whether the folder comes from another phone and still waits to be read.
bool _isForeign(AppDb db) {
  final about = _readAbout(db);
  return about != null && about['owner'] != db.getJson('savedDays');
}

/// Brings the folder up to date with the database: the newest days, as many as fit into [most].
void saveDays(AppDb db, {int most = _mostBytes}) {
  // What is there has to be read first.
  if (_isForeign(db)) return;
  final folder = savedDaysFolder(db.path);
  Directory(folder).createSync(recursive: true);

  // Written elsewhere and moved, so that Android never finds half a file.
  void write(String name, List<int> bytes) {
    final part = File('$folder-${Random().nextInt(1 << 32)}');
    try {
      part
        ..writeAsBytesSync(bytes, flush: true)
        ..renameSync(p.join(folder, name));
    } finally {
      if (part.existsSync()) part.deleteSync();
    }
  }

  final about = jsonEncode({
    'owner': db.savedDaysOwner(),
    'settings': db.getJson('settings'),
    'routes': db.getJson('routes'),
  });
  final file = _about(db);
  if (!file.existsSync() || file.readAsStringSync() != about) {
    write(p.basename(file.path), utf8.encode(about));
  }

  final there = {
    for (final f in Directory(folder).listSync().whereType<File>())
      if (f.path != file.path) p.basename(f.path): f.lengthSync(),
  };
  var total = 0;
  for (final day in db.packedNames()) {
    if (total >= most) break;
    var size = there.remove(day.name);
    if (size == null) {
      final List<int> bytes;
      try {
        bytes = db.packDay(day.key);
      } catch (e) {
        // One odd day must not keep the others out.
        debugPrint('Day not saved: $e');
        continue;
      }
      write(day.name, bytes);
      size = bytes.length;
    }
    total += size + _frame;
  }
  for (final old in there.keys) {
    File(p.join(folder, old)).deleteSync();
  }
}

/// On a new phone, before anything else looks at the settings.
void takeOverSettings(AppDb db) {
  if (!_isForeign(db)) return;
  final about = _readAbout(db)!;
  db.transaction(() {
    for (final key in const ['settings', 'routes']) {
      if (about[key] case final Json value when db.getJson(key) == null) db.putJson(key, value);
    }
  });
}

/// Reads the days of another phone, the newest first. One that cannot be read is left out;
/// when they cannot be stored, all of them stay for the next time.
void restoreDays(AppDb db, {void Function()? onDay}) {
  if (!_isForeign(db)) return;
  int start(File f) => int.tryParse(p.basename(f.path).split('-').first) ?? 0;
  final files = [
    for (final f in Directory(savedDaysFolder(db.path)).listSync().whereType<File>())
      if (f.path != _about(db).path) f,
  ]..sort((a, b) => start(b).compareTo(start(a)));
  for (final f in files) {
    final bytes = f.readAsBytesSync();
    try {
      db.addPacked(bytes);
    } on FormatException catch (e) {
      debugPrint('Day not restored: $e');
      continue;
    }
    onDay?.call();
  }
  db.putJson('savedDays', _readAbout(db)!['owner']);
}
