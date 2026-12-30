import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ski_core/ski_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'json_codec.dart';
import 'packed_track.dart';
import 'same_recording.dart';

part 'database_apart.dart';
part 'database_edits.dart';
part 'database_notes.dart';
part 'database_packed.dart';

/// [replaced] sessions were deleted or gave way to others, and only wait for the undo of that.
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
    this.edited = false,
    this.areaName,
    this.stats,
    this.note = '',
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

  /// Cut, split or joined by hand. No import may take its place any more.
  final bool edited;
  final String? areaName;
  final TrackStats? stats;
  final String note;
}

/// The phone's database.
///
/// The recorder and the screens run in different isolates and each open their
/// own connection. SQLite's WAL mode lets one read while the other writes, and
/// the file, not any isolate's memory, says whether a recording is running.
class AppDb {
  AppDb._(this._db, this.path, {required this._hasPhone});

  final Database _db;
  final String path;

  /// Whether what belongs to this phone alone lies in a file of its own, see [KeptApart].
  final bool _hasPhone;

  static Future<String> defaultPath() async =>
      p.join((await getApplicationSupportDirectory()).path, 'ski.db');

  /// Opens [path], creating it when needed. A [copy] is a backup: days, settings and routes
  /// in one file.
  static AppDb open(String path, {bool copy = false}) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA busy_timeout = 10000');
    db.execute('PRAGMA journal_mode = WAL');
    // FULL: a written batch survives even an empty battery. With one small
    // write every few seconds this costs nothing noticeable.
    db.execute('PRAGMA synchronous = FULL');
    if (!copy) {
      db.execute('ATTACH ? AS phone', [KeptApart.pathFor(path)]);
      db.execute('PRAGMA phone.journal_mode = WAL');
      db.execute('PRAGMA phone.synchronous = FULL');
    }
    final self = AppDb._(db, path, hasPhone: !copy);
    self._migrate();
    if (!copy) self._keepApart();
    return self;
  }

  void close() => _db.close();

  int get _version => _db.select('PRAGMA user_version').first.values.first! as int;

  /// Written by a newer version of the app, which may know things this one does not.
  bool get isNewer => _version > _steps.length;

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
    // hidden: 0 is shown; 1 was cut off and can come back; 2 is known better from the other
    // recording this one was joined with.
    'ALTER TABLE points ADD COLUMN hidden INTEGER NOT NULL DEFAULT 0;'
        'ALTER TABLE sessions ADD COLUMN edited INTEGER NOT NULL DEFAULT 0;',
    "ALTER TABLE sessions ADD COLUMN note TEXT NOT NULL DEFAULT '';"
        'CREATE TABLE photos(id INTEGER PRIMARY KEY AUTOINCREMENT, session INTEGER NOT NULL, '
        'added INTEGER NOT NULL, data BLOB NOT NULL);'
        'CREATE INDEX photos_of ON photos(session);',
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

  /// Both files are locked, so what is read inside is still true when it is written.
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

  /// What the days need goes with them. Everything else stays on this phone.
  String _kv(String key) => _hasPhone && !_goesWithDays.contains(key) ? 'phone.kv' : 'main.kv';

  Object? getJson(String key) {
    final rows = _db.select('SELECT v FROM ${_kv(key)} WHERE k = ?', [key]);
    return rows.isEmpty ? null : jsonDecode(rows.first['v'] as String);
  }

  void putJson(String key, Object? value) => value == null
      ? _db.execute('DELETE FROM ${_kv(key)} WHERE k = ?', [key])
      : _db.execute('INSERT OR REPLACE INTO ${_kv(key)} VALUES(?, ?)', [key, jsonEncode(value)]);

  // --------------------------------------------------------------- sessions

  static const _columns =
      'key, id, name, start, end, state, imported, detection, edited, area, stats, note';

  SessionRow _row(Row r) => SessionRow(
    key: r['key'] as int,
    id: r['id'] as String,
    name: r['name'] as String,
    start: utc(r['start']),
    end: utc(r['end']),
    state: SessionState.values.byName(r['state'] as String),
    imported: r['imported'] == 1,
    detection: r['detection'] as int,
    edited: r['edited'] == 1,
    areaName: r['area'] as String?,
    stats: r['stats'] == null ? null : statsFromJson(jsonDecode(r['stats'] as String) as Json),
    note: r['note'] as String,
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

  /// Stores complete sessions from elsewhere, all or nothing, and returns their ids. The ones
  /// they come [insteadOf] are only hidden, see [undoChange].
  List<String> addFinishedSessions(
    String name,
    List<List<TrackPoint>> sessions, {
    List<String> insteadOf = const [],
    bool imported = true,
  }) => transaction(() {
    for (final id in insteadOf) {
      _setStateOf(id, SessionState.replaced);
    }
    final given = [for (final id in insteadOf) session(id)!.key];
    return [
      for (final (i, points) in sessions.indexed)
        () {
          final row = createSession(
            name: name,
            start: points.first.time,
            end: points.last.time,
            state: SessionState.finished,
            imported: imported,
          );
          _insertPoints(row.key, 0, points);
          if (i == 0) _carryNotes(given, row.key);
          return row.id;
        }(),
    ];
  });

  /// Removes what a change [added] and brings back what it [replaced]. Returns false, having
  /// done nothing, when that is no longer there.
  bool undoChange({List<String> added = const [], List<String> replaced = const []}) =>
      transaction(() {
        if (replaced.any((id) => session(id) == null)) return false;
        added.forEach(_delete);
        for (final id in replaced) {
          _setStateOf(id, SessionState.finished);
        }
        return true;
      });

  /// Deletes for good what nobody wants back any more.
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
    final span = _db.select('SELECT min(t) a, max(t) b FROM points WHERE session = ?', [key]).first;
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

  /// Stores what was computed. With the [points] it was computed from, only if the session still
  /// has just those: it may have been cut meanwhile. Returns whether it was stored.
  bool setAnalysis(
    int key, {
    List<TrackPoint>? points,
    required int detection,
    required TrackStats stats,
    required List<Segment> segments,
    String? areaName,
    List<RunPace> paces = const [],
  }) => transaction(() {
    if (points != null) {
      final now = _db.select(
        'SELECT count(*) n, min(t) a, max(t) b FROM points WHERE session = ? AND hidden = 0',
        [key],
      ).first;
      if (now['n'] != points.length ||
          now['a'] != points.firstOrNull?.time.millisecondsSinceEpoch ||
          now['b'] != points.lastOrNull?.time.millisecondsSinceEpoch) {
        return false;
      }
    }
    _db.execute(
      'UPDATE sessions SET detection = ?, stats = ?, segments = ?, area = ?, paces = ? '
      'WHERE key = ?',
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
    return true;
  });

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
        (seconds: ((p as List)[0] as num).toDouble(), relaxedSeconds: (p[1] as num).toDouble()),
  ];

  void renameSession(String id, String name) =>
      _db.execute('UPDATE sessions SET name = ? WHERE id = ?', [name, id]);

  void deleteSession(String id) => transaction(() => _delete(id));

  /// Deletes a session in a way that [undoChange] can take back.
  void hideSession(String id) => _setStateOf(id, SessionState.replaced);

  void _delete(String id) {
    for (final (table, _) in _sessionParts) {
      _db.execute('DELETE FROM $table WHERE session = (SELECT key FROM sessions WHERE id = ?)', [
        id,
      ]);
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

  static const _pointColumns = 'session, i, t, lat, lon, ele, speed, acc, hpa, hidden';

  void _insertPoints(int session, int firstIndex, List<TrackPoint> points, {List<int>? hidden}) {
    final insert = _db.prepare(
      'INSERT INTO points($_pointColumns) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    );
    try {
      for (final (i, p) in points.indexed) {
        insert.execute([
          session,
          firstIndex + i,
          p.time.millisecondsSinceEpoch,
          p.lat,
          p.lon,
          p.ele,
          p.speed,
          p.accuracy,
          p.pressure,
          hidden?[i] ?? 0,
        ]);
      }
    } finally {
      insert.close();
    }
  }

  /// The track without what was cut off.
  List<TrackPoint> points(int session) => _points(session, 'hidden = 0');

  /// All of the recording, also what was cut off.
  List<TrackPoint> wholeTrack(int session) => _points(session, 'hidden != 2');

  List<TrackPoint> _points(int session, String where) => [
    for (final r in _db.select(
      'SELECT t, lat, lon, ele, speed, acc, hpa FROM points '
      'WHERE session = ? AND $where ORDER BY i',
      [session],
    ))
      _point(r),
  ];

  static TrackPoint _point(Row r) => TrackPoint(
    time: utc(r['t']),
    lat: r['lat'] as double,
    lon: r['lon'] as double,
    ele: r['ele'] as double?,
    speed: r['speed'] as double?,
    accuracy: r['acc'] as double?,
    pressure: r['hpa'] as double?,
  );

  /// Does something that takes a moment without holding up the calling isolate.
  Future<T> offThread<T>(T Function(AppDb db) body) => _offThread(path, body);

  static Future<T> _offThread<T>(String path, T Function(AppDb db) body) => Isolate.run(() {
    final db = AppDb.open(path);
    try {
      return body(db);
    } finally {
      db.close();
    }
  });

  /// Like [points], for whole days.
  Future<List<TrackPoint>> pointsOffThread(int session) => offThread((db) => db.points(session));

  /// Time of the newest stored point, null when there is none.
  DateTime? lastPointTime(int session) {
    final t = _db.select('SELECT t FROM points WHERE session = ? ORDER BY i DESC LIMIT 1', [
      session,
    ]).firstOrNull?['t'];
    return t == null ? null : utc(t);
  }

  // -------------------------------------------------------------- lift times

  /// Replaces the rides of a session, keeping what was already sent.
  void setLiftRides(int session, List<LiftRide> rides) => transaction(() {
    // It may have been deleted while its rides were being computed.
    if (_db.select('SELECT 1 FROM sessions WHERE key = ?', [session]).isEmpty) return;
    final sent = {
      for (final r in _db.select('SELECT start FROM lift_rides WHERE session = ? AND sent = 1', [
        session,
      ]))
        r['start'] as int,
    };
    bool wasSent(LiftRide r) => sent.any((t) => (t - r.start.millisecondsSinceEpoch).abs() < 60000);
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
    for (final r in _db.select(
      'SELECT l.lift, l.seconds FROM lift_rides l JOIN sessions s ON s.key = l.session '
      "WHERE s.state != 'replaced' ORDER BY l.start",
    )) {
      (result[r['lift'] as String] ??= []).add(r['seconds'] as int);
    }
    return result;
  }

  /// Rides recorded on this phone since [since] that no server knows yet.
  List<LiftRide> unsentLiftRides(DateTime since) => [
    for (final r in _db.select(
      'SELECT l.* FROM lift_rides l JOIN sessions s ON s.key = l.session '
      "WHERE l.sent = 0 AND s.imported = 0 AND s.state != 'replaced' AND l.start >= ? "
      'ORDER BY l.start LIMIT 50',
      [since.millisecondsSinceEpoch],
    ))
      LiftRide(liftId: r['lift'] as String, start: utc(r['start']), seconds: r['seconds'] as int),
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

  // ----------------------------------------------------------------- backup

  /// Everything about a session but its row number and id.
  static const _sessionData =
      'name, start, end, state, imported, detection, edited, area, stats, segments, paces, note';

  /// Copies all finished sessions to a new database at [path], and the [values] beside them.
  /// Nothing else gets there, above all no key to a group. Returns the number of sessions.
  int copyDaysTo(String path, {required Map<String, Object?> values}) {
    AppDb.open(path, copy: true).close();
    return _attached(path, () {
      // One file, that needs no others beside it.
      _db.execute('PRAGMA other.journal_mode = DELETE');
      // Only reads here, so that a running recording can go on writing.
      _db.execute('BEGIN');
      try {
        _db.execute(
          'INSERT INTO other.sessions(key, id, $_sessionData) '
          "SELECT key, id, $_sessionData FROM main.sessions WHERE state = 'finished'",
        );
        final count = _db.updatedRows;
        for (final (table, columns) in _sessionParts) {
          _db.execute(
            'INSERT INTO other.$table(session, $columns) SELECT session, $columns '
            'FROM main.$table WHERE session IN (SELECT key FROM other.sessions)',
          );
        }
        for (final MapEntry(:key, :value) in values.entries) {
          _db.execute('INSERT INTO other.kv VALUES(?, ?)', [key, jsonEncode(value)]);
        }
        _db.execute('COMMIT');
        return count;
      } catch (_) {
        if (!_db.autocommit) _db.execute('ROLLBACK');
        rethrow;
      }
    });
  }

  /// Copies session [key] with all that belongs to it from the database at [path], and returns
  /// its id here. It comes [insteadOf] others, see [undoChange].
  String copySessionFrom(String path, int key, {List<String> insteadOf = const []}) => _attached(
    path,
    () => transaction(() {
      for (final id in insteadOf) {
        _setStateOf(id, SessionState.replaced);
      }
      var id =
          _db.select('SELECT id FROM other.sessions WHERE key = ?', [key]).first['id'] as String;
      if (session(id) != null) id = _newId();
      _db.execute(
        'INSERT INTO main.sessions(id, $_sessionData) '
        'SELECT ?, $_sessionData FROM other.sessions WHERE key = ?',
        [id, key],
      );
      final own = _db.lastInsertRowId;
      for (final (table, columns) in _sessionParts) {
        _db.execute(
          'INSERT INTO main.$table(session, $columns) '
          'SELECT ?, $columns FROM other.$table WHERE session = ?',
          [own, key],
        );
      }
      _carryNotes([for (final old in insteadOf) session(old)!.key], own);
      return id;
    }),
  );

  /// The tables with the contents of a session, and their columns.
  static const _sessionParts = [
    ('points', 'i, t, lat, lon, ele, speed, acc, hpa, hidden'),
    ('lift_rides', 'start, lift, seconds, sent'),
    ('photos', 'added, data'),
  ];

  T _attached<T>(String path, T Function() body) {
    _db.execute('ATTACH ? AS other', [path]);
    try {
      return body();
    } finally {
      _db.execute('DETACH other');
    }
  }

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
