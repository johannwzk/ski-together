part of 'database.dart';

/// A finished day as a small file of its own, for Android's backup: everything but its photos.
/// A tenth of what it takes in the database.
extension PackedDays on AppDb {
  static const _version = 1;

  /// How fine each column is kept. 1e-7 degrees are a centimetre.
  static const _columnsOfPoints = {
    't': 1,
    'lat': 10000000,
    'lon': 10000000,
    'ele': 100,
    'speed': 100,
    'acc': 10,
    'hpa': 1000,
    'hidden': 1,
  };

  /// The names of the files for all finished days, newest first. A day that changes gets
  /// another one.
  List<({int key, String name})> packedNames() => [
    for (final r in _db.select(
      "SELECT key, id, $_dayColumns, (SELECT group_concat(start || lift || seconds || sent) "
      "FROM lift_rides WHERE session = key) rides FROM sessions WHERE state = 'finished' "
      'ORDER BY start DESC',
    ))
      (
        key: r['key'] as int,
        // Without the key, which is another one on the next phone.
        name: '${r['start']}-${r['id']}-${_mark('$_version${r.values.skip(1)}')}',
      ),
  ];

  static const _dayColumns = AppDb._sessionData;

  /// FNV-1a. Only tells one state of a day from the next.
  static String _mark(String text) {
    var h = 0x811c9dc5;
    var g = 0;
    for (final c in text.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
      g = (g * 31 + c) & 0xffffffff;
    }
    return '${h.toRadixString(16)}${g.toRadixString(16)}';
  }

  Uint8List packDay(int key) {
    final day = _db.select('SELECT id, $_dayColumns FROM sessions WHERE key = ?', [key]).first;
    final points = _db.select(
      'SELECT ${_columnsOfPoints.keys.join(', ')} FROM points WHERE session = ? ORDER BY i',
      [key],
    );
    final rides = _db.select(
      'SELECT start, lift, seconds, sent FROM lift_rides WHERE session = ?',
      [key],
    );
    final numbers = NumberPacker();
    for (final MapEntry(key: name, value: scale) in _columnsOfPoints.entries) {
      numbers.add([
        for (final r in points)
          if (r[name] case final num v) (v * scale).round() else null,
      ], steady: name == 't');
    }
    final head = utf8.encode(
      jsonEncode({
        'version': _version,
        'day': {...day},
        'rides': [for (final r in rides) r.values],
        'points': points.length,
      }),
    );
    final size = ByteData(4)..setUint32(0, head.length);
    return Uint8List.fromList(
      gzip.encode([...size.buffer.asUint8List(), ...head, ...numbers.takeBytes()]),
    );
  }

  /// Adds a day from [packDay], unless it is here already. Throws a [FormatException] when it
  /// cannot be read.
  void addPacked(Uint8List file) {
    final Json day;
    final List<List<Object?>> rides;
    final List<List<Object?>> columns;
    try {
      final bytes = Uint8List.fromList(gzip.decode(file));
      final head = 4 + ByteData.sublistView(bytes, 0, 4).getUint32(0);
      final json = jsonDecode(utf8.decode(Uint8List.sublistView(bytes, 4, head))) as Json;
      if (json['version'] != _version) throw const FormatException('Another version');
      day = json['day']! as Json;
      rides = [for (final r in json['rides']! as List) (r as List).cast()];
      final numbers = NumberUnpacker(Uint8List.sublistView(bytes, head));
      final count = json['points']! as int;
      columns = [
        for (final MapEntry(key: name, value: scale) in _columnsOfPoints.entries)
          [
            for (final n in numbers.take(count, steady: name == 't'))
              if (scale == 1 || n == null) n else n / scale,
          ],
      ];
      if (columns.take(3).any((c) => c.contains(null))) throw const FormatException('No place');
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('$e');
    }
    transaction(() {
      if (session(day['id']! as String) != null) return;
      final names = ['id', ..._dayColumns.split(', ')];
      _db.execute(
        'INSERT INTO sessions(${names.join(', ')}) VALUES(${names.map((_) => '?').join(', ')})',
        [for (final n in names) day[n]],
      );
      final key = _db.lastInsertRowId;
      final insert = _db.prepare(
        'INSERT INTO points(session, i, ${_columnsOfPoints.keys.join(', ')}) '
        'VALUES(?, ?, ${_columnsOfPoints.keys.map((_) => '?').join(', ')})',
      );
      try {
        for (var i = 0; i < columns.first.length; i++) {
          insert.execute([key, i, for (final c in columns) c[i]]);
        }
      } finally {
        insert.close();
      }
      for (final r in rides) {
        _db.execute(
          'INSERT INTO lift_rides(session, start, lift, seconds, sent) '
          'VALUES(?, ?, ?, ?, ?)',
          [key, ...r],
        );
      }
    });
  }

  /// Says which folder of saved days is that of this database.
  String savedDaysOwner() => transaction(() {
    if (getJson('savedDays') case final String owner) return owner;
    final owner = AppDb._newId();
    putJson('savedDays', owner);
    return owner;
  });
}
