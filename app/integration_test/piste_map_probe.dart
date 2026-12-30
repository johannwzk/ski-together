/// The app with invented friends and a piste map it has to load: a PDF drawn here and given
/// out by the phone itself, as large and as full as a real one. Says in the log whether every
/// size of the picture is right, and what it cost. The first file it gives out is broken.
/// Started by piste_map.py.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/map/map_repository.dart';
import 'package:skitogether/map/pdf_tiles.dart';
import 'package:skitogether/map/piste_maps.dart';
import 'package:skitogether/ui/app.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';

import '../test/ui/painted_panorama.dart';

const _pageWidth = 1257.99, _pageHeight = 926.354;

/// The panorama lies in a white margin, as on many leaflets.
const _left = 0.02, _top = 0.05, _right = 0.97;
const _wide = (_right - _left) * _pageWidth;
const _bottom = _top + 0.7 * _wide / _pageHeight;

/// Colours to find again, in the corners and in between.
final _marks = [
  for (final (i, y) in const [0.004, 0.17, 0.35, 0.53, 0.696].indexed)
    for (final (j, x) in const [0.004, 0.25, 0.5, 0.75, 0.996].indexed)
      (at: PicturePoint(x, y), color: _colors[(i * 2 + j) % _colors.length]),
];
const _colors = [(230, 0, 0), (0, 160, 0), (0, 0, 230), (230, 0, 230)];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final plan = inventedPlan();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final home = Uri.parse('http://127.0.0.1:${server.port}/');
  final map = Panorama(
    id: 'invented',
    name: 'Testberg',
    ratio: 0.7,
    season: '2026/27',
    source: PanoramaSource(
      file: home.resolve('map.pdf'),
      page: home,
      owner: 'Bergbahnen Testberg',
      bytes: plan.length,
      sha256: '${sha256.convert(plan)}',
      crop: const [_left, _top, _right, _bottom],
    ),
    lines: paintedPanorama().lines,
  );
  const list = PanoramaEntry(
    id: 'invented',
    name: 'Testberg',
    southWest: GeoPoint(46.9, 10.3),
    northEast: GeoPoint(47.2, 10.7),
  );
  // First a file that only looks like one.
  var broken = true;
  server.listen((request) async {
    final answer = request.response;
    switch (request.uri.path) {
      case '/map.pdf':
        final file = broken ? latin1.encode('%PDF-1.4\n${'0' * 200000}') : plan;
        answer.headers.set('etag', broken ? '"0"' : '"1"');
        broken = false;
        answer.contentLength = file.length;
        answer.add(file);
      case '/piste_maps/index.json':
        answer.write(jsonEncode(encodePanoramaList([list])));
      case '/piste_maps/invented.json':
        answer.write(jsonEncode(map));
      default:
        answer.statusCode = 404;
    }
    await answer.close();
  });
  final client = http.Client();
  final support = (await getApplicationSupportDirectory()).path;
  final maps = KeptPisteMaps(
    dir: '$support/probe',
    maps: MapRepository(dir: '$support/probe_maps', client: client, base: home),
    client: client,
    pdf: AndroidPdfTiles(),
  );
  _watch(maps.view);
  final world = DemoWorld(running: false)..pisteMaps = maps;
  runApp(SkiApp(services: world.services));
}

void _say(String text) => debugPrint('PROBE $text');

void _watch(ValueListenable<PisteMapView> view) {
  final clock = Stopwatch();
  final before = ProcessInfo.currentRss;
  var most = 0;
  Timer? timer;
  PisteMapPicture? checked;
  view.addListener(() {
    final now = view.value;
    if (now.preparing && !clock.isRunning) {
      clock
        ..reset()
        ..start();
      timer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => most = math.max(most, ProcessInfo.currentRss),
      );
    }
    if (now.problem case final problem?) {
      clock.stop();
      timer?.cancel();
      _say('failed: ${problem.name}');
    }
    final picture = now.picture;
    if (picture == null || checked != null) return;
    checked = picture;
    timer?.cancel();
    _say(
      'prepared in ${clock.elapsedMilliseconds} ms, the app itself had '
      '${before ~/ 1000000} MB before, at most ${most ~/ 1000000} MB',
    );
    unawaited(
      _check(picture).then((_) => _say('checked'), onError: (Object e) => _say('failed: $e')),
    );
  });
}

/// Looks for every mark in every size.
Future<void> _check(PisteMapPicture picture) async {
  if (picture.panorama == null) throw StateError('not taken for the paired file');
  // Android gives the size of a page in whole points.
  if (picture.width != 8192 || (picture.height - 8192 * 0.7).abs() > 8) {
    throw StateError('${picture.width} x ${picture.height}');
  }
  const side = PisteMapPicture.tilePx;
  for (var level = 0; level < picture.levels; level++) {
    for (final mark in _marks) {
      final x = (mark.at.x * picture.width / (1 << level)).floor();
      final y = (mark.at.y * picture.width / (1 << level)).floor();
      final tile = await picture.tile(level, x ~/ side, y ~/ side);
      final bytes = (await tile.toByteData())!;
      final at = ((y % side) * side + x % side) * 4;
      final seen = [for (var i = 0; i < 3; i++) bytes.getUint8(at + i)];
      final (r, g, b) = mark.color;
      final off = [(seen[0] - r).abs(), (seen[1] - g).abs(), (seen[2] - b).abs()].reduce(math.max);
      tile.dispose();
      if (off > 40) throw StateError('level $level at $x, $y: $seen, not ${mark.color}');
    }
  }
}

/// A PDF with the demo's lifts and pistes as [painted] puts them, on a large photo-like
/// ground and with tens of thousands of strokes.
Uint8List inventedPlan() {
  final random = math.Random(1);
  final draw = StringBuffer();
  double px(double x) => _left * _pageWidth + x * _wide;
  double py(double y) => _pageHeight - _top * _pageHeight - y * _wide;
  String n(double v) => v.toStringAsFixed(2);
  String at(double x, double y) => '${n(px(x))} ${n(py(y))}';

  draw.writeln('q ${n(_wide)} 0 0 ${n(0.7 * _wide)} ${n(px(0))} ${n(py(0.7))} cm /Im Do Q');
  for (var i = 0; i < 40000; i++) {
    final x = random.nextDouble() * 0.98, y = random.nextDouble() * 0.68;
    final to = at(x + random.nextDouble() * 0.01, y + random.nextDouble() * 0.01);
    draw.writeln(
      '0.${7 + random.nextInt(3)} 0.85 0.${7 + random.nextInt(3)} RG 0.3 w '
      '${at(x, y)} m ${at(x + 0.004, y)} ${at(x, y + 0.004)} $to c S',
    );
  }
  void line(List<GeoPoint> line, String color, double width) {
    draw.writeln('$color RG $width w 1 j 1 J');
    for (final (i, p) in line.indexed) {
      final on = painted(p);
      draw.writeln('${at(on.x, on.y)} ${i == 0 ? 'm' : 'l'}');
    }
    draw.writeln('S');
  }

  for (final p in demoSkiMap.pistes) {
    line(p.line, switch (p.difficulty) {
      Difficulty.novice || Difficulty.easy => '0.18 0.45 0.75',
      Difficulty.intermediate => '0.8 0.22 0.18',
      _ => '0.1 0.1 0.1',
    }, 4);
  }
  for (final l in demoSkiMap.lifts) {
    line(l.line, '0.3 0.3 0.3', 2);
  }
  for (final mark in _marks) {
    final (r, g, b) = mark.color;
    draw.writeln(
      '${n(r / 255)} ${n(g / 255)} ${n(b / 255)} rg '
      '${n(px(mark.at.x) - 4)} ${n(py(mark.at.y) - 4)} 8 8 re f',
    );
  }

  const w = 2400, h = 1680;
  final photo = Uint8List(w * h * 3);
  for (var y = 0, i = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      photo[i++] = 205 + (20 * math.sin(x / 90)).round() + random.nextInt(8);
      photo[i++] = 222 + (12 * math.cos(y / 70)).round() + random.nextInt(8);
      photo[i++] = 246;
    }
  }

  final out = BytesBuilder();
  final starts = <int>[];
  void object(String head, [List<int>? stream]) {
    starts.add(out.length);
    out.add(latin1.encode('${starts.length} 0 obj\n$head\n'));
    if (stream != null) {
      out
        ..add(latin1.encode('stream\n'))
        ..add(stream)
        ..add(latin1.encode('\nendstream\n'));
    }
    out.add(latin1.encode('endobj\n'));
  }

  out.add(latin1.encode('%PDF-1.4\n'));
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
  object(
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $_pageWidth $_pageHeight] '
    '/Contents 4 0 R /Resources << /XObject << /Im 5 0 R >> >> >>',
  );
  final content = zlib.encode(latin1.encode('$draw'));
  object('<< /Length ${content.length} /Filter /FlateDecode >>', content);
  object(
    '<< /Type /XObject /Subtype /Image /Width $w /Height $h /ColorSpace /DeviceRGB '
    '/BitsPerComponent 8 /Length ${photo.length} >>',
    photo,
  );
  final table = out.length;
  out.add(
    latin1.encode(
      'xref\n0 ${starts.length + 1}\n0000000000 65535 f \n'
      '${[for (final s in starts) '${'$s'.padLeft(10, '0')} 00000 n \n'].join()}'
      'trailer << /Size ${starts.length + 1} /Root 1 0 R >>\nstartxref\n$table\n%%EOF\n',
    ),
  );
  return out.takeBytes();
}
