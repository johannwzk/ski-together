part of 'database.dart';

/// Days that were deleted lie in a bin for a while. They are [SessionState.replaced] like others
/// that only wait for an undo, so that older versions of the app know what to do with them.
extension BinOfDays on AppDb {
  static const _key = 'deleted';

  /// What is in the bin and since when, the last one first.
  List<(SessionRow, DateTime)> deletedSessions() => [
    for (final MapEntry(key: id, value: at) in (_deleted() ?? const <String, DateTime>{}).entries)
      if (session(id) case final row? when row.state == SessionState.replaced) (row, at),
  ]..sort((a, b) => b.$2.compareTo(a.$2));

  /// Puts a day into the bin. [undoChange] takes it out again.
  void hideSession(String id, {DateTime? now}) => transaction(() {
    _setStateOf(id, SessionState.replaced);
    _putDeleted({...?_deleted(), id: now ?? DateTime.now()});
  });

  /// The deleted day [id], back among the others. Null when it is not in the bin, or when something
  /// else from that time is there by now.
  SessionRow? takeFromBin(String id) {
    final row = session(id);
    if (row == null || row.state != SessionState.replaced) return null;
    if (!(_deleted()?.containsKey(id) ?? false)) return null;
    if (finishedBetween(row.start, row.end).isNotEmpty) return null;
    undoChange(replaced: [id]);
    return row;
  }

  /// Deletes for good what nobody wants back any more, and what lay in the bin for long enough.
  void dropReplaced({DateTime? now}) => transaction(() {
    final today = now ?? DateTime.now();
    final replaced = [
      for (final r in _db.select("SELECT ${AppDb._columns} FROM sessions WHERE state = 'replaced'"))
        _row(r),
    ];
    // Before there was a bin: what gave way to nothing was deleted.
    final deleted =
        _deleted() ??
        {
          for (final r in replaced)
            if (finishedBetween(r.start, r.end).isEmpty) r.id: today,
        };
    final kept = <String, DateTime>{};
    for (final SessionRow(:id) in replaced) {
      if (deleted[id] case final at? when today.difference(at) < keepDeleted) {
        kept[id] = at;
      } else {
        _delete(id);
      }
    }
    _putDeleted(kept);
  });

  Map<String, DateTime>? _deleted() => switch (getJson(_key)) {
    final Map<String, Object?> days => {
      for (final MapEntry(:key, :value) in days.entries)
        key: DateTime.fromMillisecondsSinceEpoch((value! as num).toInt()),
    },
    _ => null,
  };

  void _putDeleted(Map<String, DateTime> days) =>
      putJson(_key, {for (final e in days.entries) e.key: e.value.millisecondsSinceEpoch});

  void _takeOut(Iterable<String> ids) {
    final days = _deleted();
    if (days == null || !ids.any(days.containsKey)) return;
    _putDeleted(days..removeWhere((id, _) => ids.contains(id)));
  }
}
