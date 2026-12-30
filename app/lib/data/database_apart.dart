part of 'database.dart';

/// The keys whose values lie beside the days, and go wherever these go: to a new phone and,
/// some of them, into Android's backup. A key that is not listed stays on this phone, so that
/// nothing gets out only because nobody thought of it.
const _goesWithDays = {
  'settings',
  'routes',
  'lastBackup',
  'savedDays',
  'skiTimes',
  'skiTimes.done',
  'skiTimes.session',
  'recorder.alive',
  'recorder.pausedAt',
};

/// What belongs to this phone alone: the key to the group, its invite and members, who I am in
/// a group, and which map is loaded. It lies in a second file that is in no backup.
extension KeptApart on AppDb {
  static const person = 'person';
  static const _state = 'apart';
  static const _ofPerson = {'name', 'lastServer', 'refused'};

  static String pathFor(String path) => '${p.withoutExtension(path)}-phone.db';

  static ({Json person, Json rest}) splitSettings(Json settings) => (
    person: {
      for (final e in settings.entries)
        if (_ofPerson.contains(e.key)) e.key: e.value,
    },
    rest: {
      for (final e in settings.entries)
        if (!_ofPerson.contains(e.key)) e.key: e.value,
    },
  );

  /// [book] without the ids that members have in their group. Only a shared route needs them.
  static Json anonymousRoutes(Json book) {
    Object? without(Object? route) => route is Map ? {...route, 'by': ''} : route;
    return {
      ...book,
      'saved': [for (final r in book['saved'] as List? ?? const []) without(r)],
      if (book['following'] case final following?) 'following': without(following),
    };
  }

  /// Up to 0.3.0 all of it lay beside the days. Each step is complete before the next, so that
  /// a key is never in neither file, whenever the phone goes off.
  void _keepApart() {
    _db.execute(
      'CREATE TABLE IF NOT EXISTS phone.kv(k TEXT PRIMARY KEY, v TEXT NOT NULL) WITHOUT ROWID',
    );
    if (getJson(_state) != null) return;
    final settings = getJson('settings') as Json?;
    final split = settings == null ? null : splitSettings(settings);
    transaction(() {
      const keep = 'INSERT OR IGNORE INTO phone.kv VALUES(?, ?)';
      for (final r in _db.select('SELECT k, v FROM main.kv')) {
        if (!_goesWithDays.contains(r['k'])) _db.execute(keep, [r['k'], r['v']]);
      }
      if (split != null && split.person.isNotEmpty) {
        _db.execute(keep, [person, jsonEncode(split.person)]);
      }
    });
    transaction(() {
      // Asked again: another isolate may have been faster, and more has happened since.
      if (getJson(_state) != null) return;
      for (final r in _db.select('SELECT k FROM main.kv')) {
        if (!_goesWithDays.contains(r['k'])) {
          _db.execute('DELETE FROM main.kv WHERE k = ?', [r['k']]);
        }
      }
      if (split != null) putJson('settings', split.rest);
      if (getJson('routes') case final Json book) putJson('routes', anonymousRoutes(book));
    });
    transaction(() {
      if (getJson(_state) != null) return;
      final isNew = _db
          .select('SELECT 1 FROM main.sessions UNION ALL SELECT 1 FROM main.kv LIMIT 1')
          .isEmpty;
      putJson(_state, isNew ? 'clean' : 'moved');
    });
  }

  /// SQLite only forgets where deleted values are. This writes the file anew without them, once,
  /// and not while a recording needs it. Takes a moment.
  void wipeMoved() {
    if (getJson(_state) != 'moved' || openSession() != null) return;
    _db.execute('VACUUM main');
    final busy = _db.select('PRAGMA main.wal_checkpoint(TRUNCATE)').first.values.first;
    if (busy == 0) putJson(_state, 'clean');
  }
}
