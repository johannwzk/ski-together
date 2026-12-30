import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:map_data/heights.dart';
import 'package:map_data/pmtiles.dart';
import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

/// 512 x 512 pixels, all 1234 m.
final flatTile = base64.decode(
  'UklGRi4AAABXRUJQVlA4TCEAAAAv/8F/AAdQ6RJG/wMCgWR/7xmK6H/Gf/7zn//85z//+T8A',
);

/// An archive with these entries (first tile, how many the same, content), all
/// of them in a leaf directory.
Uint8List archive(List<(int, int, List<int>)> entries) {
  List<int> varint(int v) => v < 128 ? [v] : [v & 127 | 128, ...varint(v >> 7)];
  List<int> directory(List<(int id, int run, int offset, int length)> e) {
    var last = 0;
    return gzip.encode([
      ...varint(e.length),
      for (final (id, _, _, _) in e) ...varint(id - last + 0 * (last = id)),
      for (final (_, run, _, _) in e) ...varint(run),
      for (final (_, _, _, length) in e) ...varint(length),
      for (final (_, _, offset, _) in e) ...varint(offset + 1),
    ]);
  }

  final tiles = <int>[];
  final leaf = directory([
    for (final (id, run, content) in entries)
      (id, run, (tiles..addAll(content)).length - content.length, content.length),
  ]);
  final root = directory([(entries.first.$1, 0, 0, leaf.length)]);
  final header = ByteData(127)
    ..setUint32(0, 0x504D5469)
    ..setUint16(4, 0x6C65)
    ..setUint8(6, 0x73)
    ..setUint8(7, 3)
    ..setUint8(97, 2);
  final offsets = {8: 127, 16: root.length, 40: 127 + root.length, 48: leaf.length};
  offsets[56] = 127 + root.length + leaf.length;
  offsets.forEach((at, v) => header.setUint64(at, v, Endian.little));
  return Uint8List.fromList([...header.buffer.asUint8List(), ...root, ...leaf, ...tiles]);
}

void main() {
  test('tiles are numbered as the format says', () {
    expect(PmTiles.tileId(0, 0, 0), 0);
    expect(
      [
        for (final (x, y) in [(0, 0), (0, 1), (1, 1), (1, 0)]) PmTiles.tileId(1, x, y),
      ],
      [1, 2, 3, 4],
    );
    expect(PmTiles.tileId(12, 3423, 1763), 19078479); // the example of the specification
    final all = {
      for (var x = 0; x < 32; x++)
        for (var y = 0; y < 32; y++) PmTiles.tileId(5, x, y),
    };
    expect((all.length, all.reduce(math.min), all.reduce(math.max)), (1024, 341, 1364));
  });

  test('single tiles are found in an archive', () async {
    final bytes = archive([
      (5, 2, [1, 2, 3]),
      (9, 1, [4]),
    ]);
    final tiles = await PmTiles.open(
      (from, length) async => Uint8List.sublistView(bytes, from, from + length),
    );
    Future<Uint8List?> tile(int id) {
      for (var i = 0; i < 16; i++) {
        if (PmTiles.tileId(2, i % 4, i ~/ 4) == id) return tiles.tile(2, i % 4, i ~/ 4);
      }
      throw ArgumentError(id);
    }

    expect(await tile(5), [1, 2, 3]);
    expect(await tile(6), [1, 2, 3], reason: 'the same tile again');
    expect(await tile(7), isNull);
    expect(await tile(9), [4]);
    expect(await tiles.tile(0, 0, 0), isNull);
    expect(await tiles.tile(5, 0, 0), isNull);
  });

  test('colours are metres', () {
    final heights = decodeHeights(
      base64.decode(
        'UklGRkAAAABXRUJQVlA4TDMAAAAvAkAAAC9AEEASQSqjrjXUIGTSNtRCJUzpVG/vAM9/UCd/GVIDFLKNAIfuFTiii+h/3CsA',
      ),
    );
    expect(heights, [0, 1.5, -12.25, 2500.75, 4808, 8848.5]);
  });

  test('a cell gets the heights near its lines, also across tiles', () async {
    // A plane that rises to the north and east, in web map pixels.
    const all = tileSize * 4096;
    double plane(double x, double y) => 1500 + (x - 0.529 * all) / 20 - (y - 0.355 * all) / 10;
    Future<Float32List?> tile(int x, int y) async => Float32List.fromList([
      for (var i = 0; i < tileSize * tileSize; i++)
        plane(x * tileSize + i % tileSize + 0.5, y * tileSize + i ~/ tileSize + 0.5),
    ]);
    const line = [GeoPoint(47.02, 10.42), GeoPoint(47.08, 10.48)];
    final grid = await gridOf('470_104', [line], tile);
    for (var t = 0.0; t <= 1; t += 0.01) {
      final lat = 47.02 + 0.06 * t, lon = 10.42 + 0.06 * t;
      final s = math.sin(lat * math.pi / 180);
      final x = (lon + 180) / 360 * all;
      final y = (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * all;
      expect(grid.at(lat, lon), closeTo(plane(x, y), 0.8));
      expect(grid.at(lat + 0.0015, lon - 0.0015), isNotNull, reason: '200 m beside it');
      expect(grid.at(lat + 0.004, lon - 0.004), isNull, reason: '540 m beside it');
    }
  });

  group('build', () {
    late Directory site;
    late HttpServer server;
    var asked = 0, broken = false;

    setUp(() async {
      site = Directory.systemTemp.createTempSync('heights');
      asked = 0;
      broken = false;
      final bytes = archive([(PmTiles.tileId(12, 0, 0), 1 << 24, flatTile)]);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        asked++;
        final range = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(r.headers.value('range')!)!;
        final from = int.parse(range[1]!), to = int.parse(range[2]!) + 1;
        r.response.statusCode = broken ? 404 : 206;
        r.response
          ..add(broken ? [1] : bytes.sublist(from, to))
          ..close();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      site.deleteSync(recursive: true);
    });

    void cell(String key, List<GeoPoint> line) {
      final piste = Piste(id: 'p', difficulty: Difficulty.easy, line: line);
      final map = SkiMap(areas: const [], lifts: const [], pistes: [piste]);
      File('${site.path}/cells/$key.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(encodeSkiMap(map)));
    }

    Future<HeightReport> build([Duration limit = const Duration(minutes: 1)]) => buildHeights(
      site,
      limit: limit,
      source: Uri.parse('http://localhost:${server.port}/planet.pmtiles'),
      workers: 2,
    );

    double? height(String key, double lat, double lon) => HeightGrid.decode(
      key,
      Uint8List.fromList(gzip.decode(File('${site.path}/heights/$key.bin').readAsBytesSync())),
    ).at(lat, lon);

    test('writes what is missing and keeps what is there', () async {
      cell('470_104', const [GeoPoint(47.02, 10.42), GeoPoint(47.03, 10.42)]);
      cell('-393_1755', const [GeoPoint(-39.25, 175.55), GeoPoint(-39.24, 175.55)]);
      final first = await build();
      expect((first.built, first.kept, first.left, first.failed), (2, 0, 0, 0));
      expect(height('470_104', 47.025, 10.421), 1234);
      expect(height('-393_1755', -39.245, 175.55), 1234);

      asked = 0;
      final second = await build();
      expect((second.built, second.kept, asked), (0, 2, 0));

      // A new piste further away, a cell that is gone, and no time left.
      cell('470_104', const [GeoPoint(47.02, 10.42), GeoPoint(47.06, 10.48)]);
      File('${site.path}/cells/-393_1755.json').deleteSync();
      final late = await build(Duration.zero);
      expect((late.built, late.left), (0, 1));
      expect(height('470_104', 47.06, 10.48), isNull);
      final third = await build();
      expect(third.built, 1);
      expect(height('470_104', 47.06, 10.48), 1234);
      expect(Directory('${site.path}/heights').listSync(), hasLength(1));
    });

    test('a source that fails costs nothing but the new heights', () async {
      cell('470_104', const [GeoPoint(47.02, 10.42), GeoPoint(47.03, 10.42)]);
      broken = true;
      final report = await build();
      expect((report.built, report.failed), (0, 1));
      expect(Directory('${site.path}/heights').listSync(), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
