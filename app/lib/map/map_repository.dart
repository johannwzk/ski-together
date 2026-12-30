import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ski_core/ski_core.dart';

/// Map data as published by this project's data workflow.
final mapDataBase = Uri.parse('https://johannwzk.github.io/ski-together/');

/// Lifts and pistes in files on the phone, one per map cell, fetched once and
/// kept for good so that they are there without reception.
class MapRepository {
  MapRepository({required this.dir, required this.client, Uri? base, this.now = DateTime.now})
    : base = base ?? mapDataBase;

  final String dir;
  final http.Client client;
  final Uri base;
  final DateTime Function() now;

  static const _maxAge = Duration(days: 7);

  /// An empty cell is asked for again sooner: the data may just not be there yet.
  static const _maxAgeEmpty = Duration(days: 1);
  static const _empty = '{}';

  static Future<String> defaultDir() async =>
      p.join((await getApplicationSupportDirectory()).path, 'map');

  File _cell(String key) => File(p.join(dir, 'cells', '$key.json'));
  File get _areas => File(p.join(dir, 'areas.json'));

  /// What is stored around [center]. Decoding happens off the calling isolate.
  Future<SkiMap> cached(GeoPoint center) => cachedCells(mapCellsAround(center));

  Future<SkiMap> cachedCells(Iterable<String> keys) {
    final paths = pathsOf(keys);
    return Isolate.run(() => read(paths));
  }

  List<String> pathsOf(Iterable<String> keys) => [for (final key in keys) _cell(key).path];

  /// Decodes those of the files that exist. Slow; not for the screens' isolate.
  static SkiMap read(List<String> paths) {
    final maps = <SkiMap>[];
    for (final path in paths) {
      try {
        final body = File(path).readAsStringSync();
        if (body != _empty) maps.add(decodeSkiMap((jsonDecode(body) as Map).cast()));
      } on FileSystemException {
        // Not loaded yet.
      } on FormatException {
        // From a newer data version than this app reads.
      }
    }
    return mergeSkiMaps(maps);
  }

  bool hasAll(Iterable<String> keys) => keys.every((k) => _cell(k).existsSync());

  /// Fetches the cells that are missing or old. Returns whether any changed.
  /// Throws when the network is unavailable; what did arrive is kept.
  Future<bool> refresh(Iterable<String> keys) async {
    var changed = false;
    Object? error;
    await Future.wait([
      for (final key in keys)
        () async {
          try {
            final hit = await _fetch(_cell(key), base.resolve('cells/$key.json'), emptyOn404: true);
            changed = changed || hit;
          } catch (e) {
            error = e;
          }
        }(),
    ]);
    if (error != null && !changed) throw MapOffline(error!);
    return changed;
  }

  Future<List<SkiArea>> areas() async {
    try {
      await _fetch(_areas, base.resolve('areas.json'));
    } catch (_) {
      if (!_areas.existsSync()) rethrow;
    }
    final path = _areas.path;
    return Isolate.run(
      () => decodeSkiAreas((jsonDecode(File(path).readAsStringSync()) as Map).cast()),
    );
  }

  File _pisteMap(String name) => File(p.join(dir, 'piste_maps', '$name.json'));

  /// Where there are painted piste maps. Empty when that is not known.
  Future<List<PanoramaEntry>> pisteMaps({required bool refresh}) async {
    final json = await _pisteMapJson('index', refresh ? _maxAge : null);
    try {
      return json == null ? const [] : decodePanoramaList(json);
    } on FormatException {
      return const [];
    }
  }

  /// What to know about one of them. With [refresh] it is asked for again when it is older
  /// than [maxAge].
  Future<Panorama?> pisteMap(String id, {required bool refresh, Duration maxAge = _maxAge}) async {
    final json = await _pisteMapJson(id, refresh ? maxAge : null);
    try {
      return json == null ? null : Panorama.fromJson(json);
    } on FormatException {
      return null; // For a newer version of this app.
    }
  }

  Future<Map<String, Object?>?> _pisteMapJson(String name, Duration? maxAge) async {
    final file = _pisteMap(name);
    if (maxAge != null) {
      try {
        await _fetch(file, base.resolve('piste_maps/$name.json'), maxAge: maxAge);
      } catch (_) {
        // What is there from before still counts.
      }
    }
    try {
      return (jsonDecode(await file.readAsString()) as Map).cast();
    } on FileSystemException {
      return null;
    }
  }

  Future<bool> _fetch(
    File file,
    Uri url, {
    bool emptyOn404 = false,
    Duration maxAge = _maxAge,
  }) async {
    final stat = file.statSync();
    final exists = stat.type == FileSystemEntityType.file;
    if (exists) {
      final enough = stat.size <= _empty.length ? _maxAgeEmpty : maxAge;
      if (enough > Duration.zero && now().difference(stat.modified) < enough) return false;
    }
    final response = await client
        .get(
          url,
          headers: {
            if (exists && stat.size > _empty.length)
              'if-modified-since': HttpDate.format(stat.modified),
          },
        )
        .timeout(const Duration(seconds: 20));
    switch (response.statusCode) {
      case 200:
        final body = utf8.decode(response.bodyBytes);
        jsonDecode(body); // A hotel's login page must not replace the data.
        final unchanged = exists && file.readAsStringSync() == body;
        await _replace(file, body);
        return !unchanged;
      case 304:
        file.setLastModifiedSync(now());
        return false;
      case 404 when emptyOn404:
        // Keep old data if the cell disappears; it is still better than nothing.
        if (exists) {
          file.setLastModifiedSync(now());
        } else {
          await _replace(file, _empty);
        }
        return false;
      default:
        throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
  }

  /// Both isolates may write the same file, so it always appears in one piece.
  Future<void> _replace(File file, String body) async {
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.${Isolate.current.hashCode}.tmp');
    await temp.writeAsString(body, flush: true);
    await temp.rename(file.path);
  }
}

class MapOffline implements Exception {
  const MapOffline(this.cause);
  final Object cause;

  @override
  String toString() => 'Map data unavailable: $cause';
}
