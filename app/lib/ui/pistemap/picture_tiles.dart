import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../app_api.dart';
import 'picture_camera.dart';

typedef TileId = ({int level, int x, int y});

/// The tiles of a piste map that are in the memory. Tells when another one is there.
class PictureTiles extends ChangeNotifier {
  PictureTiles(this.picture) {
    _wanted = _coarsest;
    _loadNext();
  }

  final PisteMapPicture picture;

  /// About twice what a screen needs. A tile takes one megabyte.
  static const _kept = 72;
  static const _atOnce = 3;

  /// The one used last at the end.
  final _images = <TileId, ui.Image>{};
  final _loading = <TileId>{};
  final _missing = <TileId>{};
  late List<TileId> _wanted;
  bool _disposed = false;

  /// Always kept, so that there is something to see everywhere.
  late final List<TileId> _coarsest = _tiles(
    picture.levels - 1,
    Rect.fromLTWH(0, 0, 1, picture.ratio),
  );

  /// The tile as it was drawn last; null while it is not there.
  ui.Image? operator [](TileId id) => _images[id];

  /// Where a tile belongs, in widths of the picture. Those at the edge reach beyond it.
  Rect placeOf(TileId id) {
    final side = (PisteMapPicture.tilePx << id.level) / picture.width;
    return Rect.fromLTWH(id.x * side, id.y * side, side, side);
  }

  /// The levels needed to show the picture this wide, coarsest first.
  Iterable<int> levelsFor(double widthPx, double pixelRatio) sync* {
    for (var level = picture.levels - 1; level >= 0; level--) {
      yield level;
      if ((picture.width >> level) >= widthPx * pixelRatio * 0.75) return;
    }
  }

  List<TileId> visible(int level, PictureCamera camera, Size size) {
    final from = camera.unproject(Offset.zero, size);
    return _tiles(level, Offset(from.x, from.y) & (size / camera.widthPx));
  }

  List<TileId> _tiles(int level, Rect part) {
    final side = (PisteMapPicture.tilePx << level) / picture.width;
    int last(double end, double whole) =>
        math.min((end / side).floor(), (whole / side - 1e-6).floor());
    return [
      for (
        var y = math.max(0, (part.top / side).floor());
        y <= last(part.bottom, picture.ratio);
        y++
      )
        for (var x = math.max(0, (part.left / side).floor()); x <= last(part.right, 1); x++)
          (level: level, x: x, y: y),
    ];
  }

  /// Loads what this camera shows, from the middle outwards.
  void want(PictureCamera camera, Size size, double pixelRatio) {
    final finest = levelsFor(camera.widthPx, pixelRatio).last;
    final center = Offset(camera.center.x, camera.center.y);
    double off(TileId id) => (placeOf(id).center - center).distanceSquared;
    final here = visible(finest, camera, size)..sort((a, b) => off(a).compareTo(off(b)));
    for (final id in here) {
      if (_images.remove(id) case final image?) _images[id] = image;
    }
    _wanted = [..._coarsest, ...here];
    _loadNext();
  }

  void _loadNext() {
    for (final id in _wanted) {
      if (_loading.length >= _atOnce) return;
      if (_images.containsKey(id) || _loading.contains(id) || _missing.contains(id)) continue;
      unawaited(_load(id));
    }
  }

  Future<void> _load(TileId id) async {
    _loading.add(id);
    ui.Image? image;
    try {
      image = await picture.tile(id.level, id.x, id.y);
    } catch (e) {
      debugPrint('Tile $id: $e');
    }
    _loading.remove(id);
    if (_disposed) return image?.dispose();
    if (image == null) {
      _missing.add(id);
    } else {
      _images[id] = image;
      _makeRoom();
      notifyListeners();
    }
    _loadNext();
  }

  void _makeRoom() {
    final needed = _wanted.toSet();
    final old = _images.keys
        .where((id) => id.level != picture.levels - 1 && !needed.contains(id))
        .take(math.max(0, _images.length - _kept))
        .toList();
    for (final id in old) {
      _images.remove(id)!.dispose();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }
}
