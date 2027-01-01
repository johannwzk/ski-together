import 'dart:math' as math;

import 'geo.dart';
import 'lift_times.dart';
import 'models.dart';
import 'ski_map.dart';
import 'spatial.dart';
import 'stats.dart';

/// The lift that [ride] was taken on, or null when none fits.
///
/// Works for whole rides and for the part ridden so far, with noisy points and
/// with long gaps. Going down along a lift that carries people down fits too: whether that
/// was skiing is for the caller to know, see `segmentTrack`.
Lift? matchLift(List<TrackPoint> ride, SkiMap map) {
  final track = _evenlySpaced(thinTrack(ride, 10), 40);
  if (track.length < 2) return null;
  final travelled = distanceM(track.first, track.last);
  if (travelled < 30) return null;

  final index = MapIndex.of(map).lifts;
  final candidates = {
    for (final i in [
      0,
      track.length ~/ 4,
      track.length ~/ 2,
      track.length * 3 ~/ 4,
      track.length - 1,
    ])
      ...index.near(track[i], 80),
  };
  final seconds = ride.last.time.difference(ride.first.time).inSeconds;
  Lift? best;
  var bestScore = double.infinity;
  for (final i in candidates) {
    final lift = map.lifts[i];
    final score = _liftScore(track, travelled, seconds, lift);
    if (score != null && score < bestScore) {
      best = lift;
      bestScore = score;
    }
  }
  return best;
}

/// Lower is better, null means "not this lift". Mostly the mean distance to the
/// cable in metres.
double? _liftScore(List<GeoPoint> track, double travelled, int seconds, Lift lift) {
  var sum = 0.0;
  var close = 0;
  final along = <double>[];
  for (final p in track) {
    final at = projectOnLine(p, lift.line);
    if (at == null) return null;
    sum += math.min(at.distanceM, 150);
    if (at.distanceM < 60) close++;
    along.add(at.alongM);
  }
  final mean = sum / track.length;
  if (mean > 45 || close < track.length * 0.7) return null;

  var progress = along.last - along.first;
  if (lift.twoWay || lift.type.carriesDown) progress = progress.abs();
  // Crossing below a lift or skiing down next to it makes no progress along it.
  if (progress < travelled * 0.6) return null;

  // A chairlift that starts next to a magic carpet is not the carpet.
  final length = lineLengthM(lift.line);
  if (progress > seconds * typicalLiftSpeed(lift, length) * 2.5) return null;

  // Separates lifts of different length on the same slope. Small, because a
  // ride may still be going on and its ends are detected with a delay.
  final unused = math.max(0.0, length - progress);
  return mean + math.min(15.0, unused * 0.02);
}

/// The pistes of a run in the order they were skied. Stretches off the pistes
/// add nothing and touching or crossing a piste does not count as skiing it.
List<Piste> matchPistes(List<TrackPoint> run, SkiMap map) {
  final result = <Piste>[];
  for (final s in _stretches(thinTrack(run, 12), map)) {
    final piste = s.piste;
    if (piste != null && (result.isEmpty || result.last.id != piste.id)) result.add(piste);
  }
  return result;
}

/// One stretch of a run on the same piste, or on none that counts.
class _Stretch {
  _Stretch(this.piste, this.from, this.to, this.lengthM);

  Piste? piste;

  /// Inclusive indexes into the thinned track.
  final int from;
  int to;
  double lengthM;
}

/// The whole of [track], cut where the piste changes.
List<_Stretch> _stretches(List<GeoPoint> track, SkiMap map) {
  if (track.length < 2) return const [];
  final states = _mostLikelyPistes(track, map);
  final out = <_Stretch>[];
  for (var i = 0; i < track.length; i++) {
    final piste = states[i] == null ? null : map.pistes[states[i]!];
    if (out.isEmpty || !identical(out.last.piste, piste)) {
      out.add(_Stretch(piste, i, i, 0));
    } else {
      out.last
        ..to = i
        ..lengthM += distanceM(track[i - 1], track[i]);
    }
  }
  for (final s in out) {
    final piste = s.piste;
    if (piste == null) continue;
    final needed = piste.isArea
        ? 80.0
        : math.min(80.0, math.max(30.0, lineLengthM(piste.line) * 0.6));
    if (s.lengthM < needed) s.piste = null;
  }
  return out;
}

/// Shorter ways between two pistes belong to them.
const _offPisteM = 150.0;

/// Only the way across to the next piste.
const _shortPartM = 60.0;

/// [run] cut into its pistes, each part measured on its own, in the order they
/// were skied. Parts without a feature were off the pistes. [points] is the
/// whole session that [run] points into.
List<Segment> runParts(List<TrackPoint> points, Segment run, SkiMap map) {
  final whole = points.sublist(run.startIndex, run.endIndex + 1);
  final thin = thinIndexes(whole, 12);
  final parts = <_Stretch>[];
  var open = 0; // where the next part begins
  void add(Piste? piste, int from, int to, double lengthM) {
    final last = parts.lastOrNull;
    if (last != null && (_samePiste(last.piste, piste) || lengthM < _shortPartM)) {
      last.to = to;
      last.lengthM += lengthM;
      // "30" says more than the "30, 32" of the part shared with another piste.
      if (piste != null && piste.refs.length < (last.piste?.refs.length ?? 0)) last.piste = piste;
    } else if (parts.length == 1 && last!.lengthM < _shortPartM) {
      parts[0] = _Stretch(piste, last.from, to, last.lengthM + lengthM);
    } else {
      parts.add(_Stretch(piste, from, to, lengthM));
    }
  }

  var offM = 0.0;
  void closeGap(int end) {
    if (offM >= _offPisteM) {
      add(null, open, end, offM);
      open = end;
    } else if (parts.isNotEmpty) {
      parts.last.to = end;
      open = end;
    }
    offM = 0;
  }

  final stretches = _stretches([for (final i in thin) whole[i].geo], map);
  for (final s in stretches) {
    if (s.piste == null) {
      offM += s.lengthM;
      continue;
    }
    closeGap(s.from);
    add(s.piste, open, s.to, s.lengthM);
    open = s.to;
  }
  if (stretches.isNotEmpty) closeGap(thin.length - 1);
  if (parts.isEmpty) return [run];
  return [
    for (final (i, part) in parts.indexed)
      measureSegment(
        points,
        SegmentKind.run,
        i == 0 ? run.startIndex : run.startIndex + thin[part.from],
        i == parts.length - 1 ? run.endIndex : run.startIndex + thin[part.to],
        heights: map.heights,
      ).copyWith(
        featureId: part.piste?.id,
        featureName: part.piste?.name,
        featureIds: [?part.piste?.id],
      ),
  ];
}

/// The pistes of [run] for its saved result, see [runParts].
List<PisteRide> pisteRides(List<TrackPoint> points, Segment run, SkiMap map) => [
      for (final part in runParts(points, run, map))
        if (map.pisteById[part.featureId] case final piste?)
          PisteRide(
            pisteId: piste.id,
            difficulty: piste.difficulty,
            distanceM: part.distanceM,
            ref: piste.ref,
            name: piste.name,
            maxSpeed: part.maxSpeed,
          ),
    ];

/// Maps often cut one piste into several lines.
bool _samePiste(Piste? a, Piste? b) =>
    identical(a, b) ||
    a != null &&
        b != null &&
        (a.refs.any(b.refs.contains) || a.ref == null && a.name != null && a.name == b.name);

const _offPisteCost = 3.0; // as much as skiing about 35 m from the centre line
const _switchCost = 8.0;

/// Viterbi: the cheapest sequence of pistes (index into the map, null = off
/// piste), where being far away costs per metre skied and each change costs
/// once. That keeps parallel pistes from flickering.
List<int?> _mostLikelyPistes(List<GeoPoint> track, SkiMap map) {
  final index = MapIndex.of(map).pistes;
  var costs = <int?, double>{null: 0};
  final cameFrom = <Map<int?, int?>>[];

  for (var i = 0; i < track.length; i++) {
    final from = track[math.max(0, i - 1)], to = track[math.min(track.length - 1, i + 1)];
    final heading = bearingDeg(from, to);
    // A gap in the recording says little about the place in between.
    final weight = (distanceM(from, to) / 2).clamp(8.0, 40.0) / 15;

    final previous = costs;
    int? cheapest;
    var cheapestCost = double.infinity;
    previous.forEach((state, cost) {
      if (cost < cheapestCost) {
        cheapest = state;
        cheapestCost = cost;
      }
    });

    costs = {};
    final origin = <int?, int?>{};
    void enter(int? state, double cost) {
      final stay = previous[state] ?? double.infinity;
      final change = cheapestCost + (i == 0 ? 0 : _switchCost);
      costs[state] = math.min(stay, change) + cost * weight;
      origin[state] = stay <= change ? state : cheapest;
    }

    enter(null, _offPisteCost);
    for (final candidate in index.near(track[i], 60)) {
      final cost = _pisteCost(track[i], map.pistes[candidate], heading);
      if (cost != null) enter(candidate, cost);
    }
    cameFrom.add(origin);
  }

  int? state;
  var best = double.infinity;
  costs.forEach((s, cost) {
    if (cost < best) {
      state = s;
      best = cost;
    }
  });
  final states = List<int?>.filled(track.length, null);
  for (var i = track.length - 1; i >= 0; i--) {
    states[i] = state;
    state = cameFrom[i][state];
  }
  return states;
}

double? _pisteCost(GeoPoint p, Piste piste, double heading) {
  final near = _nearness(p, piste);
  if (near == null || near.distanceM > 60) return null;
  final d = near.distanceM / 20;
  final direction = near.direction;
  if (direction == null) return d * d;
  final angle = angleBetween(direction, heading);
  // Turns point sideways all the time, so only a clear mismatch counts.
  return d * d +
      (angle > 120
          ? 2.5
          : angle > 75
          ? 1.0
          : 0.0);
}

/// Distance to a piste and its downhill direction there (none for areas).
({double distanceM, double? direction})? _nearness(GeoPoint p, Piste piste) {
  final at = projectOnLine(p, piste.line);
  if (at == null) return null;
  if (piste.isArea) {
    // A little away even when inside, so a marked line within the area wins.
    final d = insideRing(p, piste.line) ? 18.0 : at.distanceM + 18;
    return (distanceM: d, direction: null);
  }
  if (piste.line.length < 2) return (distanceM: at.distanceM, direction: null);
  final i = at.segmentIndex;
  return (distanceM: at.distanceM, direction: bearingDeg(piste.line[i], piste.line[i + 1]));
}

/// The piste at [p]. With [headingDeg], pistes leading elsewhere lose against
/// one that is slightly further away but fits the direction of travel.
Piste? nearestPiste(GeoPoint p, SkiMap map, {double maxM = 40, double? headingDeg}) {
  Piste? best;
  var bestScore = double.infinity;
  for (final i in MapIndex.of(map).pistes.near(p, maxM)) {
    final piste = map.pistes[i];
    final near = _nearness(p, piste);
    if (near == null || near.distanceM > maxM) continue;
    final direction = near.direction;
    final angle = headingDeg == null || direction == null
        ? 0.0
        : angleBetween(direction, headingDeg);
    final score =
        near.distanceM +
        (angle > 120
            ? 25
            : angle > 60
            ? 15
            : 0);
    if (score < bestScore) {
      best = piste;
      bestScore = score;
    }
  }
  return best;
}

/// The lift whose cable is closest to [p].
Lift? nearestLift(GeoPoint p, SkiMap map, {double maxM = 40}) {
  Lift? best;
  var bestM = maxM;
  for (final i in MapIndex.of(map).lifts.near(p, maxM)) {
    final at = projectOnLine(p, map.lifts[i].line);
    if (at != null && at.distanceM <= bestM) {
      best = map.lifts[i];
      bestM = at.distanceM;
    }
  }
  return best;
}

/// The ski area where most of [points] are, null outside of all of them.
SkiArea? areaOf(List<TrackPoint> points, SkiMap map) {
  if (points.isEmpty || map.areas.isEmpty) return null;
  final track = _evenlySpaced(thinTrack(points, 25), 60);
  final index = MapIndex.of(map);
  final votes = <String, int>{};
  for (final p in track) {
    final ids = <String>{
      for (final i in index.lifts.near(p, 150))
        if ((projectOnLine(p, map.lifts[i].line)?.distanceM ?? 1e9) < 150) ...map.lifts[i].areaIds,
      for (final i in index.pistes.near(p, 150))
        if ((_nearness(p, map.pistes[i])?.distanceM ?? 1e9) < 150) ...map.pistes[i].areaIds,
    };
    for (final id in ids) {
      votes[id] = (votes[id] ?? 0) + 1;
    }
  }
  SkiArea? best;
  var bestVotes = 0;
  for (final area in map.areas) {
    final v = votes[area.id] ?? 0;
    if (v > bestVotes) {
      best = area;
      bestVotes = v;
    }
  }
  return bestVotes * 5 >= track.length ? best : null;
}

/// At most [count] places at equal distances along [track], bridging gaps with
/// straight lines, so that dense and sparse stretches count the same.
List<GeoPoint> _evenlySpaced(List<GeoPoint> track, int count) {
  final length = lineLengthM(track);
  if (track.length < 2 || length == 0) return track;
  final step = length / (count - 1);
  final out = [track.first];
  var next = step, along = 0.0;
  for (var i = 0; i + 1 < track.length && out.length < count - 1; i++) {
    final a = track[i], b = track[i + 1];
    final d = distanceM(a, b);
    while (d > 0 && next <= along + d && out.length < count - 1) {
      final t = (next - along) / d;
      out.add(GeoPoint(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t));
      next += step;
    }
    along += d;
  }
  return out..add(track.last);
}
