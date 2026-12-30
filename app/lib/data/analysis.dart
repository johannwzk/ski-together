import 'dart:isolate';

import 'package:ski_core/ski_core.dart';

import '../map/map_repository.dart';
import 'database.dart';
import 'lift_rides.dart';

/// Raise this when detection in ski_core gives different results; all saved
/// sessions are then computed again from their points.
const detectionVersion = 5;

/// Computes segments, totals and area of saved sessions from their raw points.
class SessionAnalyzer {
  SessionAnalyzer({required this.db, required this.maps});

  final AppDb db;
  final MapRepository maps;

  /// Stored for a result that is final, or that lacked map data and is worth
  /// repeating once that is there.
  static const _complete = detectionVersion;
  static const _withoutMap = -detectionVersion;
  static const _withoutHeights = -detectionVersion - 1000;

  /// Brings one session up to date. Returns whether anything changed.
  Future<bool> update(SessionRow session) async {
    if (session.detection == _complete) return false;
    final cells = await _cellsOf(db.path, session.key);
    try {
      await maps.refresh(cells);
      await maps.refreshHeights(cells);
    } on MapOffline {
      // Compute without; names and lift times follow later.
    }
    final detection = _detectionWith(cells);
    if (session.detection == detection) return false;
    await _compute(db.path, maps, session.key, cells, detection);
    return true;
  }

  /// Like [update], but at once, with the map data the phone has.
  Future<void> updateNow(SessionRow session) async {
    final cells = await _cellsOf(db.path, session.key);
    await _compute(db.path, maps, session.key, cells, _detectionWith(cells));
  }

  int _detectionWith(List<String> cells) => !maps.hasAll(cells)
      ? _withoutMap
      : maps.hasHeights(cells)
      ? _complete
      : _withoutHeights;

  static Future<List<String>> _cellsOf(String path, int key) => Isolate.run(() {
    final db = AppDb.open(path);
    try {
      return cellsAlong(db.points(key));
    } finally {
      db.close();
    }
  });

  static Future<void> _compute(
    String path,
    MapRepository maps,
    int key,
    List<String> cells,
    int detection,
  ) {
    final paths = maps.pathsOf(cells);
    return Isolate.run(() {
      final db = AppDb.open(path);
      try {
        final map = MapRepository.read(paths);
        final points = db.points(key);
        final segments = [
          for (final s in segmentTrack(points, map: map))
            s.kind == SegmentKind.run ? s.copyWith(pistes: pisteRides(points, s, map)) : s,
        ];
        final stored = db.setAnalysis(
          key,
          points: points,
          detection: detection,
          stats: computeStats(points, segments),
          segments: segments,
          areaName: areaOf(points, map)?.name,
          paces: measureRuns(segments, points, map),
        );
        if (stored && !map.isEmpty) db.setLiftRides(key, completeLiftRides(segments, points, map));
      } finally {
        db.close();
      }
    });
  }
}

/// Map cells that a track passes through or close by.
List<String> cellsAlong(List<TrackPoint> points) {
  final cells = <String>{};
  TrackPoint? last;
  for (final p in points) {
    if (last != null && distanceM(last.geo, p.geo) < 500) continue;
    last = p;
    cells.addAll(mapCellsAround(p.geo, radiusM: 1500));
    // A flight or a long drive crosses hundreds of cells without any lift.
    if (cells.length > 60) break;
  }
  return cells.toList();
}
