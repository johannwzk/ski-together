import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// Picks the places that belong to the skiing: beside a piste or a lift
/// station, but not the whole village around the valley station.
class PlaceLayer {
  static const _nearM = 150.0;

  /// With this many places to eat around, it is a village.
  static const _villageCount = 6;
  static const _nearInVillageM = 40.0;

  final _all = <_Candidate>[];
  final _grid = <(int, int), List<_Candidate>>{};

  /// About 220 m of latitude; [_nearM] never spans more than two cells below 60°.
  static const _cellsPerDeg = 500;
  static (int, int) _cell(double lat, double lon) =>
      ((lat * _cellsPerDeg).floor(), (lon * _cellsPerDeg).floor());

  /// [source] is what [kept] returns with the place. Add all places before the
  /// first lift or piste.
  void add(SkiPlace place, String source) {
    final candidate = _Candidate(place, source);
    _all.add(candidate);
    (_grid[_cell(place.point.lat, place.point.lon)] ??= []).add(candidate);
  }

  void seeLift(Lift lift) {
    for (final station in [lift.bottom, lift.top]) {
      for (final c in _around([station])) {
        c.see(distanceM(c.place.point, station), station);
      }
    }
  }

  void seePiste(Piste piste) {
    // Touring routes lead through villages and forests, where only huts matter.
    final onlyHuts = piste.difficulty == Difficulty.freeride;
    for (final c in _around(piste.line)) {
      if (onlyHuts && c.place.kind != PlaceKind.hut) continue;
      final on = projectOnLine(c.place.point, piste.line);
      if (on == null) continue;
      c.see(on.distanceM, on.point);
    }
  }

  /// The places that stay, with the elevation of the piste or station beside them.
  Iterable<({SkiPlace place, String source})> kept() sync* {
    final kept = <_Candidate>{};
    for (final c in _all) {
      if (c.nearM > (_isInVillage(c) ? _nearInVillageM : _nearM)) continue;
      final p = c.place;
      // Some are mapped twice, as a building and as a point in it.
      final twice = p.name != null &&
          _around([p.point]).any((o) =>
              kept.contains(o) &&
              o.place.name == p.name &&
              distanceM(o.place.point, p.point) <= _nearM);
      if (twice) continue;
      kept.add(c);
      yield (
        place: SkiPlace(
          id: p.id,
          kind: p.kind,
          name: p.name,
          point: GeoPoint(p.point.lat, p.point.lon, c.ele),
        ),
        source: c.source,
      );
    }
  }

  bool _isInVillage(_Candidate c) =>
      c.place.kind != PlaceKind.hut &&
      _around([c.place.point])
              .where((o) => o.place.kind != PlaceKind.toilets)
              .where((o) => distanceM(o.place.point, c.place.point) <= _nearM)
              .length >
          _villageCount;

  /// Everything within [_nearM] of [line], and a little more.
  Set<_Candidate> _around(List<GeoPoint> line) {
    final cells = <(int, int)>{};
    void visit(double lat, double lon) {
      final (y, x) = _cell(lat, lon);
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          cells.add((y + dy, x + dx));
        }
      }
    }

    visit(line.first.lat, line.first.lon);
    for (var i = 0; i + 1 < line.length; i++) {
      final a = line[i], b = line[i + 1];
      final steps = (math.max((b.lat - a.lat).abs(), (b.lon - a.lon).abs()) * _cellsPerDeg).ceil();
      for (var s = 1; s <= steps; s++) {
        final t = s / steps;
        visit(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t);
      }
    }
    return {for (final cell in cells) ...?_grid[cell]};
  }
}

class _Candidate {
  _Candidate(this.place, this.source);

  final SkiPlace place;
  final String source;
  double nearM = double.infinity;
  double? ele;

  void see(double metres, GeoPoint what) {
    if (metres >= nearM) return;
    nearM = metres;
    ele = what.ele;
  }
}
