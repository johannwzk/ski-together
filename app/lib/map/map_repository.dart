import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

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

  /// The list of piste maps is tiny. A map with a fault is taken off it, and must be gone soon.
  static const _maxAgePisteMaps = Duration(hours: 1);

  /// A number that is wrong must be gone soon.
  static const _maxAgePatrols = Duration(days: 1);

  /// Heights only change when pistes are built.
  static const _maxAgeHeights = Duration(days: 60);

  static Future<String> defaultDir() async =>
      p.join((await getApplicationSupportDirectory()).path, 'map');

  File _cell(String key) => File(p.join(dir, 'cells', '$key.json'));
  File _heights(String key) => File(p.join(dir, 'heights', '$key.bin'));
  File get _areas => File(p.join(dir, 'areas.json'));

  /// What is stored around [center]. Decoding happens off the calling isolate.
  Future<SkiMap> cached(GeoPoint center) => cachedCells(mapCellsAround(center));

  Future<SkiMap> cachedCells(Iterable<String> keys) {
    final paths = pathsOf(keys);
    return Isolate.run(() => read(paths));
  }

  List<String> pathsOf(Iterable<String> keys) => [for (final key in keys) _cell(key).path];

  /// Decodes those of the files that exist, and the heights stored with them.
  /// Slow; not for the screens' isolate.
  static SkiMap read(List<String> paths) {
    final maps = <SkiMap>[
      SkiMap(areas: const [], lifts: const [], pistes: const [], heights: _readHeights(paths)),
    ];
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

  /// Heights of the ground, as far as the phone has them.
  Future<Heights> heights(Iterable<String> keys) {
    final paths = pathsOf(keys);
    return Isolate.run(() => _readHeights(paths));
  }

  static Heights _readHeights(List<String> paths) {
    final cells = <String, Uint8List>{};
    for (final path in paths) {
      final key = p.basenameWithoutExtension(path);
      final file = File(p.join(p.dirname(p.dirname(path)), 'heights', '$key.bin'));
      try {
        final packed = file.readAsBytesSync();
        if (packed.isNotEmpty) cells[key] = Uint8List.fromList(gzip.decode(packed));
      } on FileSystemException {
        // Not loaded yet.
      } on FormatException {
        // Damaged; the elevation of the phone has to do.
      }
    }
    return Heights(cells);
  }

  bool hasAll(Iterable<String> keys) => keys.every((k) => _cell(k).existsSync());

  /// Whether the heights are there wherever the map has something. Where they are not
  /// published yet, they may still come.
  bool hasHeights(Iterable<String> keys) => keys.every((k) {
    final heights = _heights(k).statSync();
    if (heights.type == FileSystemEntityType.notFound) return false;
    return heights.size > 0 || _cell(k).statSync().size <= _empty.length;
  });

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

  /// Fetches the heights that are missing or old. Returns whether any changed.
  /// Never throws: without them steepness comes from the phone's elevation.
  Future<bool> refreshHeights(Iterable<String> keys) async {
    final changed = await Future.wait([
      for (final key in keys)
        _fetchHeights(_heights(key), base.resolve('heights/$key.bin')).catchError((_) => false),
    ]);
    return changed.contains(true);
  }

  Future<bool> _fetchHeights(File file, Uri url) async {
    final stat = file.statSync();
    if (stat.type == FileSystemEntityType.file) {
      final maxAge = stat.size == 0 ? _maxAgeEmpty : _maxAgeHeights;
      if (now().difference(stat.modified) < maxAge) return false;
    }
    final response = await client.get(url).timeout(const Duration(seconds: 20));
    switch (response.statusCode) {
      case 200:
        gzip.decode(response.bodyBytes); // Again the hotel's login page.
        await _replace(file, response.bodyBytes);
        return true;
      case 404:
        // Old heights are still right.
        if (stat.size > 0) {
          file.setLastModifiedSync(now());
        } else {
          await _replace(file, const []);
        }
        return false;
      default:
        throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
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
    final json = await _pisteMapJson('index', refresh ? _maxAgePisteMaps : null);
    try {
      return json == null ? const [] : decodePanoramaList(json);
    } on FormatException {
      return const [];
    }
  }

  /// What to know about one of them. With [refresh] it is asked for again when it is older
  /// than [maxAge].
  Future<Panorama?> pisteMap(
    String id, {
    required bool refresh,
    Duration maxAge = const Duration(days: 1),
  }) async {
    final json = await _pisteMapJson(id, refresh ? maxAge : null);
    try {
      return json == null ? null : Panorama.fromJson(json);
    } on FormatException {
      return null; // For a newer version of this app.
    }
  }

  /// The numbers of ski patrols that were published last. Null when none are on the phone, or
  /// only such that a newer version of this app understands.
  Future<SkiPatrolList?> patrols({required bool refresh}) async {
    final file = File(p.join(dir, 'patrol.json'));
    final json = await _json(file, 'patrol.json', refresh ? _maxAgePatrols : null);
    try {
      return json == null ? null : SkiPatrolList.fromJson(json);
    } on FormatException {
      return null;
    }
  }

  Future<Map<String, Object?>?> _pisteMapJson(String name, Duration? maxAge) =>
      _json(_pisteMap(name), 'piste_maps/$name.json', maxAge);

  Future<Map<String, Object?>?> _json(File file, String url, Duration? maxAge) async {
    if (maxAge != null) {
      try {
        await _fetch(file, base.resolve(url), maxAge: maxAge);
      } catch (_) {
        // What is there from before still counts.
      }
    }
    try {
      final json = jsonDecode(await file.readAsString());
      return json is Map ? json.cast() : null;
    } on FileSystemException {
      return null;
    } on FormatException {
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
        await _replace(file, utf8.encode(body));
        return !unchanged;
      case 304:
        file.setLastModifiedSync(now());
        return false;
      case 404 when emptyOn404:
        // Keep old data if the cell disappears; it is still better than nothing.
        if (exists) {
          file.setLastModifiedSync(now());
        } else {
          await _replace(file, utf8.encode(_empty));
        }
        return false;
      default:
        throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
  }

  /// Both isolates may write the same file, so it always appears in one piece.
  Future<void> _replace(File file, List<int> body) async {
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.${Isolate.current.hashCode}.tmp');
    await temp.writeAsBytes(body, flush: true);
    await temp.rename(file.path);
  }
}

class MapOffline implements Exception {
  const MapOffline(this.cause);
  final Object cause;

  @override
  String toString() => 'Map data unavailable: $cause';
}
