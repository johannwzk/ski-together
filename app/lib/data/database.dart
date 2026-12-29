import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ski_core/ski_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'json_codec.dart';

/// [replaced] sessions gave way to a longer import and only wait for its undo.
enum SessionState { recording, paused, finished, replaced }

/// A session row without its points.
class SessionRow {
  const SessionRow({
    required this.key,
    required this.id,
    required this.name,
    required this.start,
    required this.end,
    required this.state,
    required this.imported,
    required this.detection,
    this.areaName,
    this.stats,
  });

  /// Row number that the points refer to.
  final int key;
  final String id;
  final String name;
  final DateTime start;

  /// Time of the last point known when the row was last written.
  final DateTime end;
  final SessionState state;
  final bool imported;

  /// Detection version [stats] and segments were computed with, 0 = provisional.
  final int detection;
  final String? areaName;
  final TrackStats? stats;
}

/// The phone's database.
///
/// The recorder and the screens run in different isolates and each open their
/// own connection. SQLite's WAL mode lets one read while the other writes, and
/// the file, not any isolate's memory, says whether a recording is running.
class AppDb {
  AppDb._(this._db, this.path);

  final Database _db;
  final String path;

  static Future<String> defaultPath() async =>
      p.join((await getApplicationSupportDirectory()).path, 'ski.db');

  /// Opens [path], creating it when needed.
  static AppDb open(String path) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA busy_timeout = 10000');
    db.execute('PRAGMA journal_mode = WAL');
    // FULL: a written batch survives even an empty battery. With one small
    // write every few seconds this costs nothing noticeable.
    db.execute('PRAGMA synchronous = FULL');
    final self = AppDb._(db, path);
    self._migrate();
    return self;
  }

  void close() => _db.close();

  int get _version => _db.select('PRAGMA user_version').first.values.first! as int;

  /// Step n brings a database from version n to n + 1.
  static const _steps = [
    '''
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
CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT NOT NULL) WITHOUT ROWID;''',
    'ALTER TABLE sessions ADD COLUMN paces TEXT;',
  ];

  void _migrate() {
    if (_version >= _steps.length) return;
    transaction(() {
      // Asked again: another isolate may have been faster.
      for (final step in _steps.skip(_version)) {
        _db.execute(step);
      }
      if (_version < _steps.length) _db.execute('PRAGMA user_version = ${_steps.length}');
    });
  }

  T transaction<T>(T Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // -------------------------------------------------------------- key/value

  Object? getJson(String key) {
    final rows = _db.select('SELECT v FROM kv WHERE k = ?', [key]);
    return rows.isEmpty ? null : jsonDecode(rows.first['v'] as String);
  }

  void putJson(String key, Object? value) => value == null
      ? _db.execute('DELETE FROM kv WHERE k = ?', [key])
      : _db.execute('INSERT OR REPLACE INTO kv VALUES(?, ?)', [key, jsonEncode(value)]);

  // --------------------------------------------------------------- sessions

  static const _columns =
      'key, id, name, start, end, state, imported, detection, area, stats';

  SessionRow _row(Row r) => SessionRow(
    key: r['key'] as int,
    id: r['id'] as String,
    name: r['name'] as String,
    start: utc(r['start']),
    end: utc(r['end']),
    state: SessionState.values.byName(r['state'] as String),
    imported: r['imported'] == 1,
    detection: r['detection'] as int,
    areaName: r['area'] as String?,
    stats: r['stats'] == null ? null : statsFromJson(jsonDecode(r['stats'] as String) as Json),
  );

  /// The recording or paused session, if any.
  SessionRow? openSession() {
    final rows = _db.select(
      "SELECT $_columns FROM sessions WHERE state IN ('recording', 'paused') "
      'ORDER BY key DESC LIMIT 1',
    );
    return rows.isEmpty ? null : _row(rows.first);
  }

  List<SessionRow> finishedSessions() => [
    for (final r in _db.select(
      "SELECT $_columns FROM sessions WHERE state = 'finished' ORDER BY start DESC",
    ))
      _row(r),
  ];

  SessionRow? session(String id) {
    final rows = _db.select('SELECT $_columns FROM sessions WHERE id = ?', [id]);
    return rows.isEmpty ? null : _row(rows.first);
  }

  SessionRow createSession({
    required String name,
    required DateTime start,
    DateTime? end,
    SessionState state = SessionState.recording,
    bool imported = false,
  }) {
    final id = _newId();
    _db.execute(
      'INSERT INTO sessions(id, name, start, end, state, imported) VALUES(?, ?, ?, ?, ?, ?)',
      [
        id,
        name,
        start.millisecondsSinceEpoch,
        (end ?? start).millisecondsSinceEpoch,
        state.name,
        imported ? 1 : 0,
      ],
    );
    return session(id)!;
  }

  /// Stores complete imported sessions, all or nothing, and returns their ids. The ones they
  /// come [insteadOf] are only hidden, see [undoImport].
  List<String> addFinishedSessions(
    String name,
    List<List<TrackPoint>> sessions, {
    List<String> insteadOf = const [],
  }) => transaction(() {
    for (final id in insteadOf) {
      _setStateOf(id, SessionState.replaced);
    }
    return [
      for (final points in sessions)
        () {
          final row = createSession(
            name: name,
            start: points.first.time,
            end: points.last.time,
            state: SessionState.finished,
            imported: true,
          );
          _insertPoints(row.key, 0, points);
          return row.id;
        }(),
    ];
  });

  /// Removes what an import [added] and brings back what it [replaced].
  void undoImport({required List<String> added, required List<String> replaced}) =>
      transaction(() {
        added.forEach(_delete);
        for (final id in replaced) {
          _setStateOf(id, SessionState.finished);
        }
      });

  /// Deletes what gave way to imports that nobody wants to undo any more.
  void dropReplaced() => transaction(() {
    final rows = _db.select("SELECT id FROM sessions WHERE state = 'replaced'");
    for (final r in rows) {
      _delete(r['id'] as String);
    }
  });

  /// Saved sessions that share some time with the one from [start] to [end].
  List<SessionRow> finishedBetween(DateTime start, DateTime end) => [
    for (final r in _db.select(
      "SELECT $_columns FROM sessions WHERE state = 'finished' AND start <= ? AND end >= ? "
      'ORDER BY start',
      [end.millisecondsSinceEpoch, start.millisecondsSinceEpoch],
    ))
      _row(r),
  ];

  void _setStateOf(String id, SessionState state) =>
      _db.execute('UPDATE sessions SET state = ? WHERE id = ?', [state.name, id]);

  void setState(int key, SessionState state) =>
      _db.execute('UPDATE sessions SET state = ? WHERE key = ?', [state.name, key]);

  /// Closes a session, from its first to its last point. One without any point is removed:
  /// there is nothing in it.
  void finishSession(int key) => transaction(() {
    final span = _db.select(
      'SELECT min(t) a, max(t) b FROM points WHERE session = ?',
      [key],
    ).first;
    if (span['a'] == null) {
      _db.execute('DELETE FROM sessions WHERE key = ?', [key]);
    } else {
      _db.execute("UPDATE sessions SET state = 'finished', start = ?, end = ? WHERE key = ?", [
        span['a'],
        span['b'],
        key,
      ]);
    }
  });

  void setAnalysis(
    int key, {
    required int detection,
    required TrackStats stats,
    required List<Segment> segments,
    String? areaName,
    List<RunPace> paces = const [],
  }) => _db.execute(
    'UPDATE sessions SET detection = ?, stats = ?, segments = ?, area = ?, paces = ? WHERE key = ?',
    [
      detection,
      jsonEncode(statsToJson(stats)),
      jsonEncode([for (final s in segments) segmentToJson(s)]),
      areaName,
      jsonEncode([
        for (final p in paces) [p.seconds, p.relaxedSeconds],
      ]),
      key,
    ],
  );

  List<Segment> segments(int key) {
    final json = _db.select('SELECT segments FROM sessions WHERE key = ?', [key]).firstOrNull;
    final text = json?['segments'] as String?;
    return text == null
        ? const []
        : [for (final s in jsonDecode(text) as List) segmentFromJson((s as Map).cast())];
  }

  /// The runs of the last ten days of skiing, for [learnPace].
  List<RunPace> recentRunPaces() => [
    for (final r in _db.select(
      "SELECT paces FROM sessions WHERE state = 'finished' AND paces != '[]' "
      'ORDER BY start DESC LIMIT 10',
    ))
      for (final p in jsonDecode(r['paces'] as String) as List)
        (
          seconds: ((p as List)[0] as num).toDouble(),
          relaxedSeconds: (p[1] as num).toDouble(),
        ),
  ];

  void renameSession(String id, String name) =>
      _db.execute('UPDATE sessions SET name = ? WHERE id = ?', [name, id]);

  void deleteSession(String id) => transaction(() => _delete(id));

  void _delete(String id) {
    for (final table in ['points', 'lift_rides']) {
      _db.execute(
        'DELETE FROM $table WHERE session = (SELECT key FROM sessions WHERE id = ?)',
        [id],
      );
    }
    _db.execute('DELETE FROM sessions WHERE id = ?', [id]);
  }

  // ----------------------------------------------------------------- points

  /// Adds [points] behind the [stored] ones. Returns false when there were others
  /// than that: a second recorder has written, or an earlier write succeeded
  /// although it reported an error. Then only what is newer is added.
  bool addPoints(int session, int stored, List<TrackPoint> points) => transaction(() {
    final last = _db.select('SELECT i, t FROM points WHERE session = ? ORDER BY i DESC LIMIT 1', [
      session,
    ]).firstOrNull;
    final next = last == null ? 0 : (last['i'] as int) + 1;
    final expected = next == stored;
    _insertPoints(session, next, [
      for (final p in points)
        if (expected || last == null || p.time.isAfter(utc(last['t']))) p,
    ]);
    return expected;
  });

  void _insertPoints(int session, int firstIndex, List<TrackPoint> points) {
    final insert = _db.prepare('INSERT INTO points VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)');
    try {
      var i = firstIndex;
      for (final p in points) {
        insert.execute([
          session,
          i++,
          p.time.millisecondsSinceEpoch,
          p.lat,
          p.lon,
          p.ele,
          p.speed,
          p.accuracy,
          p.pressure,
        ]);
      }
    } finally {
      insert.close();
    }
  }

  List<TrackPoint> points(int session) => [
    for (final r in _db.select(
      'SELECT t, lat, lon, ele, speed, acc, hpa FROM points WHERE session = ? ORDER BY i',
      [session],
    ))
      TrackPoint(
        time: utc(r['t']),
        lat: r['lat'] as double,
        lon: r['lon'] as double,
        ele: r['ele'] as double?,
        speed: r['speed'] as double?,
        accuracy: r['acc'] as double?,
        pressure: r['hpa'] as double?,
      ),
  ];

  /// Like [points], for whole days: keeps the calling isolate free.
  Future<List<TrackPoint>> pointsOffThread(int session) => _readPoints(path, session);

  static Future<List<TrackPoint>> _readPoints(String path, int session) => Isolate.run(() {
    final db = AppDb.open(path);
    try {
      return db.points(session);
    } finally {
      db.close();
    }
  });

  /// Time of the newest stored point, null when there is none.
  DateTime? lastPointTime(int session) {
    final t = _db.select(
      'SELECT t FROM points WHERE session = ? ORDER BY i DESC LIMIT 1',
      [session],
    ).firstOrNull?['t'];
    return t == null ? null : utc(t);
  }

  // -------------------------------------------------------------- lift times

  /// Replaces the rides of a session, keeping what was already sent.
  void setLiftRides(int session, List<LiftRide> rides) => transaction(() {
    // It may have been deleted while its rides were being computed.
    if (_db.select('SELECT 1 FROM sessions WHERE key = ?', [session]).isEmpty) return;
    final sent = {
      for (final r in _db.select(
        'SELECT start FROM lift_rides WHERE session = ? AND sent = 1',
        [session],
      ))
        r['start'] as int,
    };
    bool wasSent(LiftRide r) =>
        sent.any((t) => (t - r.start.millisecondsSinceEpoch).abs() < 60000);
    _db.execute('DELETE FROM lift_rides WHERE session = ?', [session]);
    for (final r in rides) {
      _db.execute('INSERT OR REPLACE INTO lift_rides VALUES(?, ?, ?, ?, ?)', [
        session,
        r.start.millisecondsSinceEpoch,
        r.liftId,
        r.seconds,
        wasSent(r) ? 1 : 0,
      ]);
    }
  });

  /// Own ride seconds per lift.
  Map<String, List<int>> ownLiftSeconds() {
    final result = <String, List<int>>{};
    for (final r in _db.select('SELECT lift, seconds FROM lift_rides ORDER BY start')) {
      (result[r['lift'] as String] ??= []).add(r['seconds'] as int);
    }
    return result;
  }

  /// Rides recorded on this phone since [since] that no server knows yet.
  List<LiftRide> unsentLiftRides(DateTime since) => [
    for (final r in _db.select(
      'SELECT l.* FROM lift_rides l JOIN sessions s ON s.key = l.session '
      'WHERE l.sent = 0 AND s.imported = 0 AND l.start >= ? ORDER BY l.start LIMIT 50',
      [since.millisecondsSinceEpoch],
    ))
      LiftRide(
        liftId: r['lift'] as String,
        start: utc(r['start']),
        seconds: r['seconds'] as int,
      ),
  ];

  void markLiftRidesSent(Iterable<LiftRide> rides) => transaction(() {
    for (final r in rides) {
      _db.execute('UPDATE lift_rides SET sent = 1 WHERE start = ? AND lift = ?', [
        r.start.millisecondsSinceEpoch,
        r.liftId,
      ]);
    }
  });

  void putGroupLiftTimes(Iterable<LiftTime> times) => transaction(() {
    for (final t in times) {
      _db.execute('INSERT OR REPLACE INTO group_lift_times VALUES(?, ?, ?)', [
        t.liftId,
        t.medianS,
        t.count,
      ]);
    }
  });

  Map<String, LiftTime> groupLiftTimes() => {
    for (final r in _db.select('SELECT * FROM group_lift_times'))
      r['lift'] as String: LiftTime(
        liftId: r['lift'] as String,
        medianS: r['median'] as int,
        count: r['count'] as int,
      ),
  };

  static final _random = Random.secure();
  static String _newId() =>
      [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}

/// One complete ride on a known lift.
class LiftRide {
  const LiftRide({required this.liftId, required this.start, required this.seconds});

  final String liftId;
  final DateTime start;
  final int seconds;
}
