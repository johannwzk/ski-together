import 'dart:io';
import 'dart:typed_data';

/// Reads [length] bytes from [from] on.
typedef ReadRange = Future<Uint8List> Function(int from, int length);

/// Finds single tiles in one big archive without downloading it.
/// The format: https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md
class PmTiles {
  PmTiles._(this._read, this._root, this._leavesAt, this._tilesAt);

  static Future<PmTiles> open(ReadRange read) async {
    final header = ByteData.sublistView(await read(0, 127));
    if (header.getUint32(0) != 0x504D5469 || header.getUint8(7) != 3) {
      throw const FormatException('Not a PMTiles archive of version 3');
    }
    int number(int at) => header.getUint64(at, Endian.little);
    if (header.getUint8(97) != 2) throw const FormatException('Directories are not gzipped');
    final root = _Directory(await read(number(8), number(16)));
    return PmTiles._(read, root, number(40), number(56));
  }

  final ReadRange _read;
  final _Directory _root;
  final int _leavesAt, _tilesAt;
  final _leaves = <int, Future<_Directory>>{};

  /// The tile as it is stored, or null where the archive has none.
  Future<Uint8List?> tile(int z, int x, int y) async {
    final id = tileId(z, x, y);
    var directory = _root;
    for (var depth = 0; depth < 4; depth++) {
      final i = directory.find(id);
      if (i < 0) return null;
      final offset = directory.offsets[i], length = directory.lengths[i];
      if (directory.runs[i] > 0) {
        if (id >= directory.ids[i] + directory.runs[i]) return null;
        return _read(_tilesAt + offset, length);
      }
      directory = await (_leaves[offset] ??= _read(
        _leavesAt + offset,
        length,
      ).then(_Directory.new));
    }
    throw const FormatException('Directories nested too deep');
  }

  /// Number of a tile along the Hilbert curve, after all tiles of lower zooms.
  static int tileId(int z, int x, int y) {
    var id = ((1 << (2 * z)) - 1) ~/ 3;
    for (var s = (1 << z) ~/ 2; s > 0; s ~/= 2) {
      final rx = x & s > 0 ? 1 : 0, ry = y & s > 0 ? 1 : 0;
      id += s * s * ((3 * rx) ^ ry);
      if (ry == 0) {
        if (rx == 1) {
          x = s - 1 - (x & (s - 1));
          y = s - 1 - (y & (s - 1));
        }
        (x, y) = (y, x);
      }
    }
    return id;
  }
}

class _Directory {
  _Directory(Uint8List packed) {
    final bytes = gzip.decode(packed);
    var at = 0;
    int number() {
      var v = 0;
      for (var shift = 0; ; shift += 7) {
        final byte = bytes[at++];
        v |= (byte & 127) << shift;
        if (byte < 128) return v;
      }
    }

    final n = number();
    var id = 0;
    ids = [for (var i = 0; i < n; i++) id += number()];
    runs = [for (var i = 0; i < n; i++) number()];
    lengths = [for (var i = 0; i < n; i++) number()];
    offsets = [];
    for (var i = 0; i < n; i++) {
      final v = number();
      offsets.add(v == 0 ? offsets[i - 1] + lengths[i - 1] : v - 1);
    }
  }

  late final List<int> ids, runs, lengths, offsets;

  /// The last entry that starts at or before [id], or -1.
  int find(int id) {
    var lo = 0, hi = ids.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      ids[mid] <= id ? lo = mid + 1 : hi = mid;
    }
    return lo - 1;
  }
}
