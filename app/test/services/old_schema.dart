import 'package:sqlite3/sqlite3.dart';

import 'helpers.dart';

/// The tables as versions 0.1.0 to 0.3.0 made them, word for word. Never change this: people
/// come from there with their real days.
const _tables = '''
CREATE TABLE sessions(
  key INTEGER PRIMARY KEY AUTOINCREMENT,
  id TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  start INTEGER NOT NULL,
  end INTEGER NOT NULL,
  state TEXT NOT NULL,
  imported INTEGER NOT NULL DEFAULT 0,
  detection INTEGER NOT NULL DEFAULT 0,
  area TEXT,
  stats TEXT,
  segments TEXT);
CREATE TABLE points(
  session INTEGER NOT NULL,
  i INTEGER NOT NULL,
  t INTEGER NOT NULL,
  lat REAL NOT NULL,
  lon REAL NOT NULL,
  ele REAL, speed REAL, acc REAL, hpa REAL,
  PRIMARY KEY(session, i)) WITHOUT ROWID;
CREATE TABLE lift_rides(
  session INTEGER NOT NULL,
  start INTEGER NOT NULL,
  lift TEXT NOT NULL,
  seconds INTEGER NOT NULL,
  sent INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(session, start)) WITHOUT ROWID;
CREATE TABLE group_lift_times(
  lift TEXT PRIMARY KEY, median INTEGER NOT NULL, count INTEGER NOT NULL) WITHOUT ROWID;
CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT NOT NULL) WITHOUT ROWID;''';

/// Writes a database as an older app left it, in [version] 1 or 2 (0.2.1 and 0.3.0), with a day
/// of 60 points, one imported from a file, if [running] one that is being recorded, and the
/// settings and other [values].
void writeOldDb(
  String path, {
  required int version,
  bool running = false,
  Map<String, String> values = const {'settings': '{"name":"Mia"}'},
}) {
  final db = sqlite3.open(path)
    ..execute('PRAGMA journal_mode = WAL')
    ..execute(_tables);
  if (version > 1) db.execute('ALTER TABLE sessions ADD COLUMN paces TEXT');
  db.execute('PRAGMA user_version = $version');
  const second = 1000, day = 86400 * second;
  final from = t0.millisecondsSinceEpoch;
  for (final (i, (name, state, imported)) in [
    ('Old day', 'finished', 0),
    ('From a file', 'finished', 1),
    if (running) ('Today', 'recording', 0),
  ].indexed) {
    final start = from + i * day;
    db.execute(
      'INSERT INTO sessions(id, name, start, end, state, imported) VALUES(?, ?, ?, ?, ?, ?)',
      ['id-$i', name, start, start + 59 * second, state, imported],
    );
    for (var s = 0; s < 60; s++) {
      db.execute('INSERT INTO points VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)', [
        i + 1,
        s,
        start + s * second,
        45 - s * 0.00008,
        1.0,
        2000 - s * 1.5,
        8.5,
        4.0,
        null,
      ]);
    }
    db.execute('INSERT INTO lift_rides VALUES(?, ?, ?, ?, 1)', [i + 1, start, 'lift', 300]);
  }
  for (final MapEntry(:key, :value) in values.entries) {
    db.execute('INSERT INTO kv VALUES(?, ?)', [key, value]);
  }
  db.close();
}
