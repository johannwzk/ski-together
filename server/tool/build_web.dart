/// Builds the page for following a group in the browser and packs it into
/// `build/server.dart`, from which the server is compiled:
///
///     dart run tool/build_web.dart
///     dart compile exe build/server.dart
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// The last major version that also comes as plain scripts, which older phones run too.
const _mapLibre = 'maplibre-gl@5.24.2';

/// Name on our server, path in the package, and the checksum that it must have.
const _mapLibreFiles = [
  (
    'maplibre-gl.js',
    'dist/maplibre-gl-csp.js',
    '14a009703ef66cf393b25ceebec2a2ecaf29d3bca09141b811a94c68bc008ad1',
  ),
  (
    'maplibre-gl-worker.js',
    'dist/maplibre-gl-csp-worker.js',
    '46c0bbcf88ecb561572360061be97f9dead0e97f2f3acb0f5b4d84e90ffb586c',
  ),
  (
    'maplibre-gl.css',
    'dist/maplibre-gl.css',
    'ab1e70d59ec40465bae7e7030da2f3ccf28133fd502e62bd598eefbadfd7a732',
  ),
  (
    'maplibre-gl-license.txt',
    'LICENSE.txt',
    'ee5fc05a0677eaf69601d2c7db0d9ecd6cc27c3abc1d0733bc9ed34707cf8ef2',
  ),
];

const _mirrors = ['https://unpkg.com', 'https://cdn.jsdelivr.net/npm'];

Future<void> main() async {
  final server = File.fromUri(Platform.script).parent.parent;
  final app = '${server.parent.path}/app';
  final out = Directory('${server.path}/build')..createSync();

  final files = <String, List<int>>{
    'main.js': _compile('${server.path}/web/main.dart', '${out.path}/web.js'),
    for (final name in ['style.css', 'map_style.json', 'manifest.webmanifest'])
      name: File('${server.path}/web/$name').readAsBytesSync(),
    for (final weight in ['Regular', 'SemiBold', 'Bold'])
      'Barlow-$weight.ttf': File('$app/fonts/Barlow-$weight.ttf').readAsBytesSync(),
    'Barlow-license.txt': File('$app/fonts/OFL.txt').readAsBytesSync(),
    for (final (name, icon) in [
      ('icon-180.png', 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png'),
      ('icon-1024.png', 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'),
      ('icon-192.png', 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png'),
    ])
      name: File('$app/$icon').readAsBytesSync(),
  };
  final cache = Directory('${out.path}/$_mapLibre')..createSync();
  for (final (name, path, checksum) in _mapLibreFiles) {
    files[name] = await _fetch(path, checksum, File('${cache.path}/$name'));
  }

  final code = StringBuffer('''
// Written by tool/build_web.dart.
import 'package:ski_together_server/server.dart';

Future<void> main(List<String> args) => runServer(args, web: WebFiles(_files));

const _files = {
''');
  final zip = GZipCodec(level: 9);
  var total = 0;
  files.forEach((name, bytes) {
    final zipped = zip.encode(bytes);
    total += zipped.length;
    stdout.writeln('${name.padRight(26)}${_kb(bytes.length)}${_kb(zipped.length)} zipped');
    code.writeln("  '$name': '${base64.encode(zipped)}',");
  });
  code.writeln('};');
  File('${out.path}/server.dart').writeAsStringSync('$code');
  stdout.writeln('build/server.dart holds ${files.length} files,${_kb(total)}');
}

String _kb(int bytes) => '${(bytes / 1024).toStringAsFixed(1).padLeft(8)} KB';

List<int> _compile(String source, String target) {
  final result = Process.runSync(Platform.resolvedExecutable, [
    'compile',
    'js',
    '-O2',
    '--no-source-maps',
    '-o',
    target,
    source,
  ]);
  if (result.exitCode != 0) {
    stderr.write('${result.stdout}${result.stderr}');
    exit(1);
  }
  return File(target).readAsBytesSync();
}

Future<List<int>> _fetch(String path, String checksum, File cached) async {
  bool good(List<int> bytes) => '${sha256.convert(bytes)}' == checksum;
  if (cached.existsSync()) {
    final bytes = cached.readAsBytesSync();
    if (good(bytes)) return bytes;
  }
  final http = HttpClient();
  try {
    for (final mirror in _mirrors) {
      final url = '$mirror/$_mapLibre/$path';
      try {
        final response = await (await http.getUrl(Uri.parse(url))).close();
        final bytes = [for (final part in await response.toList()) ...part];
        if (response.statusCode == 200 && good(bytes)) {
          cached.writeAsBytesSync(bytes);
          return bytes;
        }
        stderr.writeln('$url: status ${response.statusCode} or wrong checksum');
      } on IOException catch (e) {
        stderr.writeln('$url: $e');
      }
    }
  } finally {
    http.close();
  }
  stderr.writeln('Could not get $path of $_mapLibre.');
  exit(1);
}
