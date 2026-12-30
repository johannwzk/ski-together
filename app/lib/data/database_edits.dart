part of 'database.dart';

/// Changing a finished day by hand. Nothing recorded is thrown away: what is cut off is only
/// hidden, and a day that gives way to others is kept until nobody can want it back.
extension DayEdits on AppDb {
  /// Shows only the part [from]..[to] of a day, of all that was ever recorded of it. Returns
  /// false, having done nothing, when hardly anything would be left.
  bool cut(String id, DateTime from, DateTime to) => transaction(() {
    final row = _finished(id);
    if (row == null) return false;
    final span = [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch];
    final left = _db.select(
      'SELECT count(*) n FROM points WHERE session = ? AND hidden != 2 AND t BETWEEN ? AND ?',
      [row.key, ...span],
    );
    if ((left.first['n'] as int) < 2) return false;
    _db.execute(
      'UPDATE points SET hidden = NOT (t BETWEEN ? AND ?) WHERE session = ? AND hidden != 2',
      [...span, row.key],
    );
    _edited(row.key);
    return true;
  });

  /// Makes two days of one, the second from [at] on. Returns their ids, or null, having done
  /// nothing, when one of them would be empty. Undone by [undoChange].
  List<String>? split(String id, DateTime at) => transaction(() {
    final row = _finished(id);
    if (row == null) return null;
    final all = _marked(row.key);
    final parts = [
      [
        for (final p in all)
          if (p.point.time.isBefore(at)) p,
      ],
      [
        for (final p in all)
          if (!p.point.time.isBefore(at)) p,
      ],
    ];
    if (parts.any((part) => part.where((p) => p.hidden == 0).length < 2)) return null;
    _setStateOf(id, SessionState.replaced);
    return [
      for (final (i, part) in parts.indexed) _addEdited(row.name, part, from: [row], notes: i == 0),
    ];
  });

  /// Makes one day of two. Where both know the same time, the one with more detail counts.
  /// Returns its id, or null, having done nothing, when one is gone. Undone by [undoChange].
  String? join(String id, String other) => transaction(() {
    final rows = [?_finished(id), ?_finished(other)]..sort((a, b) => a.start.compareTo(b.start));
    if (id == other || rows.length < 2) return null;
    final tracks = [for (final r in rows) _marked(r.key)]
      ..sort((a, b) => _shownDetail(b).compareTo(_shownDetail(a)));
    final [main, rest] = tracks;
    final all = [...main, ..._withoutKnown(rest, main)]
      ..sort((a, b) => a.point.time.compareTo(b.point.time));
    // What was cut off between the two stays away, whatever is done to the ends of the day.
    final first = all.indexWhere((p) => p.hidden == 0);
    final last = all.lastIndexWhere((p) => p.hidden == 0);
    for (var i = first; i < last; i++) {
      if (all[i].hidden == 1) all[i] = (point: all[i].point, hidden: 2);
    }
    for (final r in rows) {
      _setStateOf(r.id, SessionState.replaced);
    }
    return _addEdited(rows.first.name, all, from: rows);
  });

  SessionRow? _finished(String id) => switch (session(id)) {
    final row? when row.state == SessionState.finished => row,
    _ => null,
  };

  List<_Marked> _marked(int key) => [
    for (final r in _db.select(
      'SELECT t, lat, lon, ele, speed, acc, hpa, hidden FROM points WHERE session = ? ORDER BY i',
      [key],
    ))
      (point: AppDb._point(r), hidden: r['hidden'] as int),
  ];

  /// A new session [from] others, with their [notes].
  String _addEdited(
    String name,
    List<_Marked> track, {
    required List<SessionRow> from,
    bool notes = true,
  }) {
    final shown = track.where((p) => p.hidden == 0);
    final row = createSession(
      name: name,
      start: shown.first.point.time,
      end: shown.last.point.time,
      state: SessionState.finished,
      imported: from.every((r) => r.imported),
    );
    _insertPoints(
      row.key,
      0,
      [for (final p in track) p.point],
      hidden: [for (final p in track) p.hidden],
    );
    // Above all which ride times the server has already got.
    for (final r in from) {
      _db.execute(
        'INSERT OR REPLACE INTO lift_rides SELECT ?, start, lift, seconds, sent '
        'FROM lift_rides WHERE session = ? AND start BETWEEN ? AND ?',
        [
          row.key,
          r.key,
          track.first.point.time.millisecondsSinceEpoch,
          track.last.point.time.millisecondsSinceEpoch,
        ],
      );
    }
    if (notes) _carryNotes([for (final r in from) r.key], row.key);
    _edited(row.key);
    return row.id;
  }

  /// Start and end follow the points shown, and all numbers have to be computed anew.
  void _edited(int key) => _db.execute(
    'UPDATE sessions SET edited = 1, detection = 0, stats = NULL, segments = NULL, paces = NULL, '
    'start = (SELECT min(t) FROM points WHERE session = ?1 AND hidden = 0), '
    'end = (SELECT max(t) FROM points WHERE session = ?1 AND hidden = 0) WHERE key = ?1',
    [key],
  );
}

typedef _Marked = ({TrackPoint point, int hidden});

double _shownDetail(List<_Marked> track) => detailOf([
  for (final p in track)
    if (p.hidden == 0) p.point,
]);

/// Marks the points of [track] at times that [other] shows.
List<_Marked> _withoutKnown(List<_Marked> track, List<_Marked> other) {
  final shown = [
    for (final p in other)
      if (p.hidden == 0) p.point.time,
  ];
  var j = 0;
  bool known(DateTime t) {
    while (j + 1 < shown.length && !shown[j + 1].isAfter(t)) {
      j++;
    }
    final next = shown[min(j + 1, shown.length - 1)];
    return !t.isBefore(shown[j]) &&
        !t.isAfter(next) &&
        // In a longer gap the other one knows better, even if it was only a break.
        next.difference(shown[j]).inSeconds <= 60;
  }

  return [for (final p in track) known(p.point.time) ? (point: p.point, hidden: 2) : p];
}
