import 'dart:typed_data';

/// Numbers that hardly change from one to the next, in few bytes: only the changes are kept,
/// small ones in a single byte. Null has its own mark.
class NumberPacker {
  final _out = BytesBuilder(copy: false);

  /// [steady] is for numbers that grow evenly, like the time.
  void add(Iterable<int?> values, {bool steady = false}) {
    var last = 0, step = 0;
    for (final v in values) {
      if (v == null) {
        _out.addByte(0);
        continue;
      }
      final change = v - last;
      _write(change - step);
      last = v;
      if (steady) step = change;
    }
  }

  void _write(int change) {
    // Signs go into the lowest bit; one more leaves 0 for null.
    var n = (change >= 0 ? change * 2 : -change * 2 - 1) + 1;
    while (n > 0x7f) {
      _out.addByte(n & 0x7f | 0x80);
      n >>= 7;
    }
    _out.addByte(n);
  }

  Uint8List takeBytes() => _out.takeBytes();
}

class NumberUnpacker {
  NumberUnpacker(this._bytes);

  final Uint8List _bytes;
  int _at = 0;

  List<int?> take(int count, {bool steady = false}) {
    var last = 0, step = 0;
    return [
      for (var i = 0; i < count; i++)
        switch (_read()) {
          0 => null,
          final n => () {
            final z = n - 1;
            final change = (z.isEven ? z ~/ 2 : -(z + 1) ~/ 2) + step;
            if (steady) step = change;
            return last += change;
          }(),
        },
    ];
  }

  int _read() {
    var n = 0;
    for (var shift = 0; ; shift += 7) {
      if (_at == _bytes.length || shift > 56) throw const FormatException('Cut off');
      final b = _bytes[_at++];
      n |= (b & 0x7f) << shift;
      if (b < 0x80) return n;
    }
  }
}
