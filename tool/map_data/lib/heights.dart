import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' show decodeWebP;
import 'package:ski_core/ski_core.dart';

import 'pmtiles.dart';

/// Mapterhorn puts the open height models of many countries into one archive:
/// 10 m and finer in the Alps, 30 m where there is nothing better.
final mapterhorn = Uri.parse('https://download.mapterhorn.com/planet.pmtiles');

/// About 13 m per pixel in the Alps. The next zoom would need more than 4000
/// archives and changes the steepness by less than half a degree.
const _zoom = 12;
const tileSize = 512;

/// Who skis beside a piste is rarely further away from it.
const _reachM = 300.0;

/// Metres above sea level of one tile of [_zoom], row by row from the north
/// west corner; null where there is no tile.
typedef ReadTile = Future<Float32List?> Function(int x, int y);

class HeightReport {
  int kept = 0, built = 0, left = 0, failed = 0, bytes = 0;

  @override
  String toString() =>
      'heights: $built cells built, $kept kept, $left left for next time, $failed failed\n'
      'total ${(bytes / 1e6).toStringAsFixed(1)} MB';
}

/// Writes `heights/<cell>.bin` in [site] for every cell of its map.
///
/// Heights do not change, so those that are there already stay unless a piste
/// or lift has moved out of them. Cells that cannot be done within [limit] are
/// left for the next build, the ones with the most pistes come first.
Future<HeightReport> buildHeights(
  Directory site, {
  required Duration limit,
  Uri? source,
  int workers = 4,
}) async {
  final clock = Stopwatch()..start();
  final report = HeightReport();
  final folder = await Directory('${site.path}/heights').create();
  final cells = {
    for (final f in Directory('${site.path}/cells').listSync().whereType<File>())
      f.uri.pathSegments.last.split('.').first: f.lengthSync(),
  };
  for (final old in folder.listSync().whereType<File>()) {
    if (!cells.containsKey(old.uri.pathSegments.last.split('.').first)) old.deleteSync();
  }

  // Neighbours share tiles, so one worker does them together.
  final blocks = <String, List<String>>{};
  for (final key in cells.keys) {
    final [lat, lon] = key.split('_').map(int.parse).toList();
    (blocks['${(lat / 5).floor()}_${(lon / 5).floor()}'] ??= []).add(key);
  }
  int size(List<String> keys) => keys.fold(0, (sum, key) => sum + cells[key]!);
  final queue = blocks.values.toList()..sort((a, b) => size(a).compareTo(size(b)));

  Future<void> work() async {
    while (queue.isNotEmpty) {
      final keys = queue.removeLast();
      final path = site.path, from = source ?? mapterhorn, rest = limit - clock.elapsed;
      final done = await Isolate.run(() => _buildBlock(path, keys, from, rest));
      report
        ..kept += done.kept
        ..built += done.built
        ..left += done.left
        ..failed += done.failed;
    }
  }

  await Future.wait([for (var i = 0; i < workers; i++) work()]);
  report.bytes = folder.listSync().whereType<File>().fold(0, (sum, f) => sum + f.lengthSync());
  return report;
}

Future<HeightReport> _buildBlock(String site, List<String> keys, Uri source, Duration limit) async {
  final clock = Stopwatch()..start();
  final report = HeightReport();
  final client = HttpClient()
    ..userAgent = 'ski-together-map-data'
    ..maxConnectionsPerHost = 3;
  Future<PmTiles>? archive;
  final tiles = <(int, int), Future<Float32List?>>{};
  Future<Float32List?> tile(int x, int y) => tiles[(x, y)] ??= () async {
    final open = archive ??= PmTiles.open((from, length) => _range(client, source, from, length));
    final bytes = await (await open).tile(_zoom, x, y);
    return bytes == null ? null : decodeHeights(bytes);
  }();
  try {
    for (final key in keys) {
      final file = File('$site/heights/$key.bin');
      try {
        final json = jsonDecode(File('$site/cells/$key.json').readAsStringSync()) as Map;
        final lines = _linesOf(decodeSkiMap(json.cast()));
        if (_covers(file, key, lines)) {
          report.kept++;
        } else if (clock.elapsed > limit) {
          report.left++;
        } else {
          final grid = await gridOf(key, lines, tile);
          final temp = File('${file.path}.tmp');
          temp.writeAsBytesSync(GZipCodec(level: 9).encode(grid.encode()));
          temp.renameSync(file.path);
          report.built++;
        }
      } on Exception catch (e) {
        // One bad cell or tile must not cost the others.
        stderr.writeln('$key: $e');
        report.failed++;
        archive = null;
        tiles.clear();
      }
    }
  } finally {
    client.close(force: true);
  }
  return report;
}

List<List<GeoPoint>> _linesOf(SkiMap map) => [
  for (final l in map.lifts) l.line,
  for (final p in map.pistes) p.line,
];

/// Whether all [lines] have heights in [file] already.
bool _covers(File file, String key, List<List<GeoPoint>> lines) {
  if (!file.existsSync()) return false;
  final HeightGrid grid;
  try {
    grid = HeightGrid.decode(key, Uint8List.fromList(gzip.decode(file.readAsBytesSync())));
  } on FormatException {
    return false;
  }
  for (final (row, col) in _nodesAlong(grid, lines)) {
    if (!grid.has(row, col)) return false;
  }
  return true;
}

/// The heights of a cell within reach of its [lines].
Future<HeightGrid> gridOf(String key, List<List<GeoPoint>> lines, ReadTile tile) async {
  final grid = HeightGrid(key);
  final width = grid.cols + 1;
  final near = Uint8List((HeightGrid.rows + 1) * width);
  final stepM = mapCellDeg * _mPerDeg / HeightGrid.rows, reach = (_reachM / stepM).ceil();
  final half = [for (var d = -reach; d <= reach; d++) math.sqrt(reach * reach - d * d).floor()];
  for (final (row, col) in _nodesAlong(grid, lines, margin: reach)) {
    for (var d = -reach; d <= reach; d++) {
      final r = row + d;
      if (r < 0 || r > HeightGrid.rows) continue;
      final from = math.max(0, col - half[d + reach]),
          to = math.min(grid.cols, col + half[d + reach]);
      if (from <= to) near.fillRange(r * width + from, r * width + to + 1, 1);
    }
  }

  // Heights belong to the middle of a pixel, hence the half.
  const all = tileSize * (1 << _zoom);
  final ys = [for (var r = 0; r <= HeightGrid.rows; r++) _mercatorY(grid.latOf(r)) * all - 0.5];
  final xs = [for (var c = 0; c < width; c++) (grid.lonOf(c) + 180) / 360 * all - 0.5];
  final wanted = <(int, int)>{};
  for (var i = 0; i < near.length; i++) {
    if (near[i] == 0) continue;
    final x = xs[i % width].floor(), y = ys[i ~/ width].floor();
    wanted
      ..add((x ~/ tileSize, y ~/ tileSize))
      ..add(((x + 1) ~/ tileSize, (y + 1) ~/ tileSize));
    if ((x + 1) % tileSize == 0 && (y + 1) % tileSize == 0) {
      wanted
        ..add((x ~/ tileSize, (y + 1) ~/ tileSize))
        ..add(((x + 1) ~/ tileSize, y ~/ tileSize));
    }
  }
  final tiles = Map.fromIterables(
    wanted,
    await Future.wait([for (final (x, y) in wanted) tile(x, y)]),
  );
  double pixel(int x, int y) =>
      tiles[(x ~/ tileSize, y ~/ tileSize)]?[y % tileSize * tileSize + x % tileSize] ?? double.nan;
  for (var i = 0; i < near.length; i++) {
    if (near[i] == 0) continue;
    final x = xs[i % width], y = ys[i ~/ width];
    final x0 = x.floor(), y0 = y.floor(), fx = x - x0, fy = y - y0;
    final metres =
        (pixel(x0, y0) * (1 - fx) + pixel(x0 + 1, y0) * fx) * (1 - fy) +
        (pixel(x0, y0 + 1) * (1 - fx) + pixel(x0 + 1, y0 + 1) * fx) * fy;
    if (!metres.isNaN) grid.set(i ~/ width, i % width, metres);
  }
  return grid;
}

const _mPerDeg = earthRadiusM * math.pi / 180;

/// From the north (0) to the south (1) edge of the web map.
double _mercatorY(double lat) {
  final s = math.sin(lat * math.pi / 180);
  return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
}

/// Grid nodes next to [lines], also those up to [margin] steps outside of it.
Set<(int, int)> _nodesAlong(HeightGrid grid, List<List<GeoPoint>> lines, {int margin = 0}) {
  final south = grid.latOf(0), west = grid.lonOf(0);
  final nodes = <(int, int)>{};
  for (final line in lines) {
    double? lastY, lastX;
    for (final p in line) {
      final y = (p.lat - south) / mapCellDeg * HeightGrid.rows;
      final x = (p.lon - west) / mapCellDeg * grid.cols;
      final fromY = lastY ?? y, fromX = lastX ?? x;
      final steps = math.max(1, math.max((y - fromY).abs(), (x - fromX).abs()).ceil());
      for (var s = 0; s <= steps; s++) {
        final row = (fromY + (y - fromY) * s / steps).round();
        final col = (fromX + (x - fromX) * s / steps).round();
        if (row < -margin || row > HeightGrid.rows + margin) continue;
        if (col < -margin || col > grid.cols + margin) continue;
        nodes.add((row, col));
      }
      lastY = y;
      lastX = x;
    }
  }
  return nodes;
}

/// Metres from the colours of a tile ("Terrarium").
Float32List decodeHeights(Uint8List webp) {
  final image = decodeWebP(webp);
  if (image == null) throw const FormatException('Not a WebP picture');
  final out = Float32List(image.width * image.height);
  var i = 0;
  for (final p in image) {
    out[i++] = p.r * 256 + p.g + p.b / 256 - 32768;
  }
  return out;
}

Future<Uint8List> _range(HttpClient client, Uri url, int from, int length) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return await _rangeOnce(client, url, from, length).timeout(const Duration(seconds: 60));
    } on Exception {
      if (attempt == 4) rethrow;
      await Future<void>.delayed(Duration(seconds: 2 * attempt * attempt));
    }
  }
}

Future<Uint8List> _rangeOnce(HttpClient client, Uri url, int from, int length) async {
  final request = await client.getUrl(url);
  request.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-${from + length - 1}');
  final response = await request.close();
  if (response.statusCode != HttpStatus.partialContent) {
    // Never read on: without a range this would be the whole archive.
    unawaited(response.listen(null).cancel());
    throw HttpException('HTTP ${response.statusCode}', uri: url);
  }
  final bytes = BytesBuilder(copy: false);
  await response.forEach(bytes.add);
  if (bytes.length != length) throw HttpException('Cut off', uri: url);
  return bytes.takeBytes();
}
