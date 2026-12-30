import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'map_data_controller.dart';
import 'map_server.dart';
import 'offline_area.dart';
import 'region_store.dart';

/// Keeps the background map of one ski area.
///
/// Tile addresses carry the date of the map data and change every week, so the
/// address of the kept tiles is stored too and handed to the map style.
class KeptMapController implements OfflineMapController {
  KeptMapController({
    required this.db,
    required this.regions,
    required this.mapData,
    required this.recorder,
    required this.group,
    required this.client,
    this.storageFull = _isStorageFull,
    Future<bool> Function()? online,
    this.now = DateTime.now,
    this.stallLimit = const Duration(seconds: 60),
  }) : online = online ?? _canReachServer {
    final saved = db.getJson(_key) as Map?;
    _kept = saved?['kept'] == null ? null : _Kept.fromJson((saved!['kept'] as Map).cast());
    _dismissed = saved?['dismissed'] as bool? ?? false;
    // The app was closed in the middle of a download.
    if (saved?['loading'] case final Map area) _failed = offlineAreaFromJson(area.cast());
    _show();
    mapData.view.addListener(_look);
    recorder.live.addListener(_look);
    group.view.addListener(_look);
  }

  final AppDb db;
  final RegionStore regions;
  final CachedMapDataController mapData;
  final RecorderController recorder;
  final GroupController group;
  final http.Client client;

  final Future<bool> Function() online;
  final Future<bool> Function() storageFull;
  final DateTime Function() now;

  /// MapLibre goes on trying for ever; after this long without progress the
  /// person hears about it.
  final Duration stallLimit;

  static const _key = 'offlineMap';

  /// The most the tile server's terms allow for one download.
  static const _maxBytes = 50000000;

  final _view = ValueNotifier(const OfflineMapView());
  _Kept? _kept;
  OfflineArea? _here;
  OfflineArea? _loading;
  OfflineArea? _failed;
  double _progress = 0;
  bool _full = false;
  bool _dismissed = false;
  bool _offer = false;

  GeoPoint? _located;
  SkiMap? _seenMap;
  GeoPoint? _seenAt;
  DateTime? _askedOnline;

  /// Ends the running download early: true when the person wants that.
  Completer<bool>? _stop;

  @override
  ValueListenable<OfflineMapView> get view => _view;

  void _show() => _view.value = OfflineMapView(
    here: _here,
    offer: _offer,
    loading: _loading,
    progress: _progress,
    failed: _failed,
    storageFull: _full,
    kept: _kept?.area,
    keptAt: _kept?.at,
    tiles: _kept?.tiles,
  );

  void _save() => db.putJson(_key, {
    'kept': _kept?.toJson(),
    'dismissed': _dismissed,
    'loading': (_loading ?? _failed)?.toJson(),
  });

  // ------------------------------------------------------------------- offer

  @override
  void located(GeoPoint at) {
    _located = at;
    _look();
  }

  GeoPoint? get _whereWeAre {
    final own = recorder.live.value.last?.geo ?? _located;
    if (own != null) return own;
    final friends = [for (final m in group.view.value.others) ?m.position]
      ..sort((a, b) => b.time.compareTo(a.time));
    return friends.firstOrNull?.geo;
  }

  /// Runs with every new position, so it has to be cheap mostly.
  void _look() {
    final data = mapData.view.value;
    if (data.status == MapDataStatus.loading) return;
    final we = _whereWeAre;
    final at = we ?? mapData.center;
    final seenAt = _seenAt;
    final same =
        identical(data.map, _seenMap) &&
        (at == seenAt || at != null && seenAt != null && distanceM(at, seenAt) < 1000);
    if (!same) {
      _seenMap = data.map;
      _seenAt = at;
      final here = at == null ? null : offlineAreaAt(data.map, at);
      final lookedAt = mapData.center;
      _here = here ?? (lookedAt == null ? null : offlineAreaAt(data.map, lookedAt));
      _show();
    }
    if (we != null) unawaited(_maybeOffer(we));
  }

  Future<void> _maybeOffer(GeoPoint we) async {
    final here = _here;
    bool wanted() => !_offer && !_dismissed && _loading == null && _failed == null && _here != null;
    if (here == null || !wanted() || !here.contains(we)) return;
    if (_kept?.area case final kept? when kept.id == here.id || kept.contains(we)) return;
    final asked = _askedOnline;
    if (asked != null && now().difference(asked) < const Duration(minutes: 1)) return;
    _askedOnline = now();
    if (!await online() || !wanted()) return;
    _offer = true;
    _show();
  }

  static Future<bool> _canReachServer() async {
    try {
      final found = await InternetAddress.lookup(Uri.parse(mapTilesInfo).host);
      return found.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// MapLibre does not say so; with a full storage it just gets no further.
  static Future<bool> _isStorageFull() async {
    const room = 5000000, noSpaceLeft = 28;
    try {
      final dir = await (await getTemporaryDirectory()).createTemp('room');
      try {
        await File('${dir.path}/test').writeAsBytes(Uint8List(room), flush: true);
      } finally {
        await dir.delete(recursive: true);
      }
      return false;
    } on FileSystemException catch (e) {
      return e.osError?.errorCode == noSpaceLeft;
    } catch (_) {
      return false;
    }
  }

  @override
  void dismissOffer() {
    _dismissed = true;
    _offer = false;
    _failed = null;
    _save();
    _show();
  }

  // ---------------------------------------------------------------- download

  @override
  Future<void> keep(OfflineArea area) async {
    if (_loading != null) return;
    _loading = area;
    _failed = null;
    _offer = false;
    _progress = 0;
    _save();
    _show();
    final before = _kept;
    var cancelled = false;
    final stop = _stop = Completer();
    try {
      final kept = await _download(area, stop.future);
      if (kept == null) {
        cancelled = true;
      } else {
        _kept = kept;
      }
    } catch (e) {
      debugPrint('Keeping the map failed: $e');
      _full = await storageFull();
      _failed = area;
    }
    _loading = null;
    _stop = null;
    _save();
    _show();
    if (_kept != before || cancelled || _failed != null) await _tidyUp();
  }

  /// Null when cancelled.
  Future<_Kept?> _download(OfflineArea area, Future<bool> stop) async {
    final tiles = await _tileAddress();
    final (server, style) = await _serveStyle(tiles);
    int? id;
    final done = Completer<bool>();
    void end(Object error) => done.isCompleted ? null : done.completeError(error);
    Timer? stall;
    var last = -1.0;
    void progressed(double share) {
      if (share <= last) return;
      last = share;
      stall?.cancel();
      stall = Timer(stallLimit, () => end(TimeoutException('No progress', stallLimit)));
      // The total grows while the list of things to fetch is made.
      if (share > _progress) {
        _progress = share;
        _show();
      }
    }

    progressed(0);
    final events = regions
        .download(area, style, (v) => id = v)
        .listen(
          (event) {
            final (share, bytes) = event;
            if (bytes > _maxBytes) return end(StateError('Larger than allowed: $bytes bytes'));
            progressed(share);
          },
          onError: end,
          onDone: () => done.isCompleted ? null : done.complete(true),
        );
    unawaited(stop.then((_) => done.isCompleted ? null : done.complete(false)));
    try {
      if (!await done.future) return null;
      final region = id;
      if (region == null) throw StateError('Downloaded without an id');
      return _Kept(
        area: area.withBytes(await regions.sizeOf(region)),
        region: region,
        tiles: tiles,
        at: now(),
      );
    } finally {
      stall?.cancel();
      await events.cancel();
      await server.close(force: true);
    }
  }

  Future<String> _tileAddress() async {
    final response = await client
        .get(Uri.parse(mapTilesInfo), headers: {'user-agent': 'SkiTogether'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
    final info = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    return (info['tiles'] as List).first as String;
  }

  /// Tells MapLibre what to download. For that it asks for a style over HTTP
  /// only: a file it never opens, and never says so.
  Future<(HttpServer, String)> _serveStyle(String tiles) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(offlineStyle(tiles)));
      unawaited(request.response.close());
    });
    // MapLibre remembers styles by address, so each download has its own.
    final name = now().millisecondsSinceEpoch;
    return (server, 'http://${server.address.address}:${server.port}/$name.json');
  }

  @override
  Future<void> remove() async {
    // Whoever cancels or removes it does not want to be asked for it again.
    _dismissed = true;
    if (_loading != null) {
      final stop = _stop;
      if (stop != null && !stop.isCompleted) stop.complete(true);
      return;
    }
    _kept = null;
    _failed = null;
    _save();
    _show();
    await _tidyUp();
  }

  /// Deletes what belongs to no kept map.
  Future<void> _tidyUp() async {
    try {
      await regions.deleteAllBut(_kept?.region);
    } catch (e) {
      debugPrint('Old maps stay until the next download: $e');
    }
  }

  void dispose() {
    mapData.view.removeListener(_look);
    recorder.live.removeListener(_look);
    group.view.removeListener(_look);
  }
}

/// The least a style needs for MapLibre to fetch the tiles and both fonts.
Map<String, Object?> offlineStyle(String tiles) => {
  'version': 8,
  'glyphs': mapGlyphs,
  'sources': {
    'land': {
      'type': 'vector',
      'tiles': [tiles],
      'maxzoom': mapTilesMaxZoom,
    },
  },
  'layers': [
    for (final font in [mapFontBold, mapFontRegular])
      {
        'id': font.first,
        'type': 'symbol',
        'source': 'land',
        'source-layer': 'place',
        'layout': {
          'text-field': ['get', 'name'],
          'text-font': font,
        },
      },
  ],
};

class _Kept {
  const _Kept({required this.area, required this.region, required this.tiles, required this.at});

  final OfflineArea area;
  final int region;
  final String tiles;
  final DateTime at;

  Map<String, Object?> toJson() => {
    'area': area.toJson(),
    'region': region,
    'tiles': tiles,
    'at': at.millisecondsSinceEpoch,
  };

  static _Kept fromJson(Map<String, Object?> j) => _Kept(
    area: offlineAreaFromJson((j['area']! as Map).cast()),
    region: j['region']! as int,
    tiles: j['tiles']! as String,
    at: DateTime.fromMillisecondsSinceEpoch(j['at']! as int),
  );
}
