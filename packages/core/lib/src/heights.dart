import 'dart:math' as math;
import 'dart:typed_data';

import 'map_data.dart';

/// Version of the format written by [HeightGrid.encode].
const int heightFormatVersion = 1;

/// Heights of the ground in one map cell: whole metres on a grid of about 15 m,
/// known only near pistes and lifts.
///
/// Rounding to metres costs half a degree of steepness, but makes the files
/// half as big. A finer grid would not show more: the source has about 13 m.
class HeightGrid {
  HeightGrid(String key) : this._(key, _colsFor(key));

  HeightGrid._(String key, this.cols)
    : _south = _degrees(key, 0),
      _west = _degrees(key, 1),
      _metres = Int16List((rows + 1) * (cols + 1)) {
    _metres.fillRange(0, _metres.length, _unknown);
  }

  /// Steps from the south to the north edge. Both edges have heights, so that a
  /// place never needs those of the next cell.
  static const rows = 741;

  /// Steps from west to east.
  final int cols;

  final double _south, _west;
  final Int16List _metres;

  static const _unknown = -32768;

  static double _degrees(String key, int part) => int.parse(key.split('_')[part]) * mapCellDeg;

  static int _colsFor(String key) {
    final middle = (_degrees(key, 0) + mapCellDeg / 2) * math.pi / 180;
    return math.max(1, (rows * math.cos(middle)).round());
  }

  double latOf(int row) => _south + row * mapCellDeg / rows;
  double lonOf(int col) => _west + col * mapCellDeg / cols;

  bool has(int row, int col) => _metres[row * (cols + 1) + col] != _unknown;

  void set(int row, int col, double metres) =>
      _metres[row * (cols + 1) + col] = metres.round().clamp(-1000, 9000);

  /// Metres above sea level between the four nearest known heights, or null.
  double? at(double lat, double lon) {
    final y = (lat - _south) / mapCellDeg * rows, x = (lon - _west) / mapCellDeg * cols;
    if (!(y > -0.001 && x > -0.001 && y < rows + 0.001 && x < cols + 0.001)) return null;
    final row = y.floor().clamp(0, rows - 1), col = x.floor().clamp(0, cols - 1);
    final i = row * (cols + 1) + col, up = i + cols + 1;
    final a = _metres[i], b = _metres[i + 1], c = _metres[up], d = _metres[up + 1];
    if (a == _unknown || b == _unknown || c == _unknown || d == _unknown) return null;
    final fx = x - col, fy = y - row;
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy;
  }

  /// Row by row: how many are unknown, how many are known, and by how much each
  /// of those differs from what its neighbours suggest. Compresses well.
  Uint8List encode() {
    final out = BytesBuilder(copy: false)..addByte(heightFormatVersion);
    void number(int v) {
      while (v >= 128) {
        out.addByte(v & 127 | 128);
        v >>= 7;
      }
      out.addByte(v);
    }

    for (var i = 0; i < _metres.length;) {
      final from = i;
      while (i < _metres.length && _metres[i] == _unknown) {
        i++;
      }
      number(i - from);
      final known = i;
      while (i < _metres.length && _metres[i] != _unknown) {
        i++;
      }
      number(i - known);
      for (var k = known; k < i; k++) {
        final off = _metres[k] - _guess(k);
        number(off < 0 ? -2 * off - 1 : 2 * off);
      }
    }
    return out.takeBytes();
  }

  /// Reads [encode]. Throws a [FormatException] for anything else.
  factory HeightGrid.decode(String key, Uint8List bytes) {
    if (bytes.isEmpty || bytes[0] != heightFormatVersion) {
      throw const FormatException('Unknown format of heights');
    }
    final grid = HeightGrid(key);
    final metres = grid._metres;
    var at = 1;
    int number() {
      var v = 0;
      for (var shift = 0; at < bytes.length && shift < 35; shift += 7) {
        final byte = bytes[at++];
        v |= (byte & 127) << shift;
        if (byte < 128) return v;
      }
      throw const FormatException('Damaged heights');
    }

    for (var i = 0; i < metres.length;) {
      i += number();
      final end = i + number();
      if (end > metres.length) throw const FormatException('Damaged heights');
      for (; i < end; i++) {
        final v = number();
        metres[i] = grid._guess(i) + (v.isOdd ? -(v + 1) ~/ 2 : v ~/ 2);
      }
    }
    return grid;
  }

  int _guess(int i) {
    final width = cols + 1;
    final first = i % width == 0;
    final left = first ? _unknown : _metres[i - 1];
    final below = i < width ? _unknown : _metres[i - width];
    final corner = first || i < width ? _unknown : _metres[i - width - 1];
    if (left == _unknown) return below == _unknown ? 0 : below;
    return below == _unknown || corner == _unknown ? left : left + below - corner;
  }
}

/// Heights of the ground in several map cells, by the name of the cell.
class Heights {
  Heights(Map<String, Uint8List> encoded)
    : _cells = {for (final MapEntry(:key, :value) in encoded.entries) key: _Cell(key, value)};

  const Heights._(this._cells);

  static const none = Heights._({});

  final Map<String, _Cell> _cells;

  bool get isEmpty => _cells.isEmpty;

  /// Metres above sea level; null where nothing is known.
  double? at(double lat, double lon) =>
      _cells.isEmpty ? null : _cells[mapCellKey(lat, lon)]?.grid?.at(lat, lon);

  static Heights merge(Iterable<Heights> all) {
    final cells = {for (final h in all) ...h._cells};
    return cells.isEmpty ? none : Heights._(cells);
  }
}

/// Unpacked when first asked for: a day needs only few of the cells around.
class _Cell {
  _Cell(this._key, this._bytes);

  final String _key;
  final Uint8List _bytes;

  late final HeightGrid? grid = _read();

  HeightGrid? _read() {
    try {
      return HeightGrid.decode(_key, _bytes);
    } on FormatException {
      return null;
    }
  }
}
