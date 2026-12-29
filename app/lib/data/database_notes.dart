part of 'database.dart';

/// What a person adds to a day. The photos are small copies inside the database: so they come
/// along with everything that is done to a day, and into its backup.
extension DayNotes on AppDb {
  void setNote(String id, String note) =>
      _db.execute('UPDATE sessions SET note = ? WHERE id = ?', [note, id]);

  void addPhotos(String id, List<Uint8List> photos) => transaction(() {
    final key = session(id)?.key;
    if (key == null) return;
    for (final data in photos) {
      _db.execute('INSERT INTO photos(session, added, data) VALUES(?, ?, ?)', [
        key,
        DateTime.now().millisecondsSinceEpoch,
        data,
      ]);
    }
  });

  /// The photos of each session, by its row number, in the order they were added.
  Map<int, List<int>> photoIds() {
    final result = <int, List<int>>{};
    for (final r in _db.select('SELECT session, id FROM photos ORDER BY session, id')) {
      (result[r['session'] as int] ??= []).add(r['id'] as int);
    }
    return result;
  }

  Uint8List? photo(int id) =>
      _db.select('SELECT data FROM photos WHERE id = ?', [id]).firstOrNull?['data'] as Uint8List?;

  /// Takes a photo away and returns what brings it back to its place.
  void Function()? removePhoto(int id) {
    final row = _db.select('SELECT session, added, data FROM photos WHERE id = ?', [
      id,
    ]).firstOrNull;
    if (row == null) return null;
    _db.execute('DELETE FROM photos WHERE id = ?', [id]);
    return () => _db.execute(
      'INSERT OR IGNORE INTO photos(id, session, added, data) SELECT ?1, ?2, ?3, ?4 '
      'WHERE EXISTS (SELECT 1 FROM sessions WHERE key = ?2)',
      [id, row['session'], row['added'], row['data']],
    );
  }

  /// Note and photos of the sessions [from] go along to [to], nothing twice.
  void _carryNotes(List<int> from, int to, {String schema = 'main'}) {
    String note(String schema, int key) =>
        _db.select('SELECT note FROM $schema.sessions WHERE key = ?', [key]).first['note']
            as String;
    final notes = {note('main', to).trim(), for (final key in from) note(schema, key).trim()}
      ..remove('');
    _db.execute('UPDATE main.sessions SET note = ? WHERE key = ?', [notes.join('\n\n'), to]);
    for (final key in from) {
      _db.execute(
        'INSERT INTO main.photos(session, added, data) '
        'SELECT ?1, added, data FROM $schema.photos WHERE session = ?2 '
        'AND data NOT IN (SELECT data FROM main.photos WHERE session = ?1) ORDER BY id',
        [to, key],
      );
    }
  }

  /// Adds to a day what a backup at [path] knows of it as session [key], if there is no note
  /// or no photo here yet.
  void fillNotesFrom(String path, int key, String id) => _attached(
    path,
    () => transaction(() {
      final own = session(id);
      if (own == null) return;
      if (own.note.isEmpty) {
        _db.execute(
          'UPDATE main.sessions SET note = (SELECT note FROM other.sessions WHERE key = ?) '
          'WHERE key = ?',
          [key, own.key],
        );
      }
      _db.execute(
        'INSERT INTO main.photos(session, added, data) '
        'SELECT ?1, added, data FROM other.photos WHERE session = ?2 '
        'AND NOT EXISTS (SELECT 1 FROM main.photos WHERE session = ?1) ORDER BY id',
        [own.key, key],
      );
    }),
  );
}
