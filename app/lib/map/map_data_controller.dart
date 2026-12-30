import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'map_repository.dart';

class CachedMapDataController implements MapDataController {
  CachedMapDataController({
    required this.db,
    required this.maps,
    this.onNewData,
    this.fetchLiftTimes,
  }) {
    reloadLiftTimes();
  }

  final AppDb db;
  final MapRepository maps;

  /// Called when cells arrived from the network.
  final void Function()? onNewData;

  /// Asks the group's server for ride times of these lifts.
  final Future<List<LiftTime>?> Function(List<String> liftIds)? fetchLiftTimes;

  final _view = ValueNotifier(MapDataView(status: MapDataStatus.none, map: SkiMap.empty()));
  Set<String> _shown = const {};

  /// The place asked for last.
  GeoPoint? center;
  bool _complete = false;
  DateTime _lastTry = DateTime.fromMillisecondsSinceEpoch(0);
  Set<String>? _wanted;
  Future<void>? _loading;

  List<SkiArea>? _areas;
  Map<String, List<int>> _own = const {};
  Map<String, LiftTime> _group = const {};
  final Map<String, LiftEstimate> _estimates = {};

  @override
  ValueListenable<MapDataView> get view => _view;

  @override
  Future<void> ensureAround(GeoPoint center) {
    this.center = center;
    final cells = mapCellsAround(center).toSet();
    final known = _shown.containsAll(cells);
    final retry = DateTime.now().difference(_lastTry) > const Duration(minutes: 1);
    if (known && (_complete || !retry)) return Future.value();
    _wanted = cells;
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    while (_wanted != null) {
      final cells = _wanted!;
      _wanted = null;
      _lastTry = DateTime.now();
      if (!_shown.containsAll(cells)) {
        final map = await maps.cachedCells(cells);
        _shown = cells;
        _complete = false;
        _view.value = MapDataView(status: MapDataStatus.loading, map: map);
      }
      try {
        if (await maps.refresh(cells)) {
          _view.value = MapDataView(
            status: MapDataStatus.loading,
            map: await maps.cachedCells(cells),
          );
          onNewData?.call();
        }
        if (await maps.refreshHeights(mapCellsAround(center!, radiusM: 6000))) {
          _view.value = MapDataView(
            status: MapDataStatus.loading,
            map: await maps.cachedCells(cells),
          );
        }
      } catch (_) {
        // Decided below: old data is fine, missing data is not.
      }
      _complete = maps.hasAll(cells);
      _view.value = MapDataView(
        status: _complete ? MapDataStatus.ready : MapDataStatus.offline,
        map: _view.value.map,
      );
      if (_wanted == null) unawaited(refreshGroupLiftTimes());
    }
  }

  @override
  Future<List<SkiArea>> searchAreas(String query) async {
    final words = _fold(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final areas = _areas ??= await maps.areas();
    final hits = <(int, SkiArea)>[];
    for (final area in areas) {
      final name = _fold(area.name);
      if (!words.every(name.contains)) continue;
      final rank = name.startsWith(words.first) ? 0 : (name.contains(' ${words.first}') ? 1 : 2);
      hits.add((rank, area));
    }
    hits.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2.name.compareTo(b.$2.name));
    return [for (final h in hits.take(50)) h.$2];
  }

  /// Makes "Sölden" findable as "solden" and "soelden".
  static String _fold(String s) {
    var t = s.toLowerCase().replaceAll(RegExp(r'[-/,.()|]+'), ' ');
    const plain = {
      'ä': 'a', 'ö': 'o', 'ü': 'u', 'ß': 'ss', 'à': 'a', 'á': 'a', 'â': 'a', 'å': 'a', //
      'ç': 'c', 'č': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i',
      'î': 'i', 'ï': 'i', 'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ø': 'o', 'š': 's',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ý': 'y', 'ž': 'z', '’': "'",
    };
    plain.forEach((from, to) => t = t.replaceAll(from, to));
    return t.replaceAll('oe', 'o').replaceAll('ae', 'a').replaceAll('ue', 'u');
  }

  @override
  LiftEstimate liftEstimate(Lift lift) => _estimates[lift.id] ??= _estimate(lift);

  LiftEstimate _estimate(Lift lift) {
    final own = _own[lift.id] ?? const [];
    final group = _group[lift.id];
    final e = estimateLiftRide(lift, ownSeconds: own, group: group);
    final ownOnly = estimateLiftRide(lift, ownSeconds: own);
    return LiftEstimate(
      seconds: e.seconds,
      samples: e.samples,
      source: ownOnly.fromSamples
          ? LiftEstimateSource.mine
          : e.fromSamples
          ? LiftEstimateSource.group
          : e.fromMapData
          ? LiftEstimateSource.mapData
          : LiftEstimateSource.guess,
    );
  }

  void reloadLiftTimes() {
    _own = db.ownLiftSeconds();
    _group = db.groupLiftTimes();
    _estimates.clear();
  }

  Future<void> refreshGroupLiftTimes() async {
    final ids = [for (final l in _view.value.map.lifts.take(1000)) l.id];
    if (ids.isEmpty) return;
    try {
      final times = await fetchLiftTimes?.call(ids);
      if (times == null || times.isEmpty) return;
      db.putGroupLiftTimes(times);
      reloadLiftTimes();
    } catch (_) {
      // Estimates simply stay as they are.
    }
  }
}
