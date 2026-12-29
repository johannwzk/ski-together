import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The files of the page for following a group in the browser. They are part of the
/// program, see `tool/build_web.dart`; without them the server only offers the app.
class WebFiles {
  /// [packed] holds each file by name, gzipped and in base64. It stays like that until
  /// somebody asks for it.
  WebFiles(this._packed) : version = _versionOf(_packed);

  static final none = WebFiles(const {});

  final Map<String, String> _packed;
  final Map<String, Uint8List> _zipped = {};

  /// Changes with the content. It is part of the address, so browsers may keep the
  /// files for good and still get new ones after an update.
  final String version;

  bool get isEmpty => _packed.isEmpty;
  String get base => '/web/$version/';

  static String _versionOf(Map<String, String> packed) {
    final names = packed.keys.toList()..sort();
    final all = [for (final n in names) '$n ${sha256.convert(ascii.encode(packed[n]!))}'];
    return sha256.convert(utf8.encode(all.join('\n'))).toString().substring(0, 12);
  }

  static const _types = {
    'js': 'text/javascript; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'json': 'application/json',
    'webmanifest': 'application/manifest+json',
    'png': 'image/png',
    'ttf': 'font/ttf',
    'txt': 'text/plain; charset=utf-8',
  };

  /// Answers with the file, or returns false when there is none.
  Future<bool> send(HttpRequest r, String version, String name) async {
    final packed = _packed[name];
    if (packed == null || version != this.version) return false;
    final zipped = _zipped[name] ??= base64.decode(packed);
    final accepted = r.headers['accept-encoding']?.join(',') ?? '';
    final asIs = accepted.contains('gzip');
    final bytes = asIs ? zipped : gzip.decode(zipped);
    final response = r.response;
    try {
      response.headers
        ..set('content-type', _types[name.split('.').last] ?? 'application/octet-stream')
        ..set('cache-control', 'public, max-age=31536000, immutable')
        ..set('vary', 'accept-encoding')
        ..set('x-content-type-options', 'nosniff');
      if (asIs) response.headers.set('content-encoding', 'gzip');
      response
        ..contentLength = bytes.length
        ..add(bytes);
      await response.close();
    } on Object {
      // The browser went away before everything was sent; nothing to do.
    }
    return true;
  }
}
