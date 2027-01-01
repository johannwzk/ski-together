import 'dart:math' as math;

import 'models.dart';

/// Waiting for somebody, a queue, a look at the map. Lunch takes longer.
const shortBreak = Duration(minutes: 5);

/// The same day without its breaks of up to [limit]: each counts as part of the run before
/// it, else of the run after it, else of the next lift. The pieces of a run that was only
/// interrupted become one again.
///
/// Only the times grow. Lengths, heights and speeds stay those of the movement. A short
/// break after a lift stays as long as nobody knows what follows.
List<Segment> joinShortBreaks(List<Segment> segments, {Duration limit = shortBreak}) {
  final out = <Segment>[];
  Segment? waiting;
  for (final s in segments) {
    final last = out.lastOrNull;
    if (s.kind == SegmentKind.rest && s.duration <= limit) {
      if (waiting == null && last?.kind == SegmentKind.run) {
        out.last = _stretched(last!, last, s);
      } else {
        waiting = waiting == null ? s : _stretched(s, waiting, s);
      }
      continue;
    }
    var next = s;
    if (waiting != null) {
      if (s.kind == SegmentKind.rest) {
        out.add(waiting);
      } else {
        next = _stretched(s, waiting, s);
      }
      waiting = null;
    }
    if (next.kind == SegmentKind.run &&
        last?.kind == SegmentKind.run &&
        next.start.difference(last!.end) <= limit) {
      out.last = _oneRun(last, next);
    } else {
      out.add(next);
    }
  }
  if (waiting != null) out.add(waiting);
  return out;
}

/// [s] from the start of [first] to the end of [last].
Segment _stretched(Segment s, Segment first, Segment last) => Segment(
  kind: s.kind,
  startIndex: first.startIndex,
  endIndex: last.endIndex,
  start: first.start,
  end: last.end,
  distanceM: s.distanceM,
  ascentM: s.ascentM,
  descentM: s.descentM,
  startEle: s.startEle,
  endEle: s.endEle,
  maxSpeed: s.maxSpeed,
  avgSpeed: s.avgSpeed,
  avgSlopeDeg: s.avgSlopeDeg,
  maxSlopeDeg: s.maxSlopeDeg,
  featureId: s.featureId,
  featureName: s.featureName,
  featureIds: s.featureIds,
  pistes: s.pistes,
);

Segment _oneRun(Segment a, Segment b) {
  final length = a.distanceM + b.distanceM;
  // Named after the piste that made up most of it.
  final main = b.featureId != null && (a.featureId == null || b.distanceM > a.distanceM) ? b : a;
  return Segment(
    kind: SegmentKind.run,
    startIndex: a.startIndex,
    endIndex: b.endIndex,
    start: a.start,
    end: b.end,
    distanceM: length,
    ascentM: a.ascentM + b.ascentM,
    descentM: a.descentM + b.descentM,
    startEle: a.startEle ?? b.startEle,
    endEle: b.endEle ?? a.endEle,
    maxSpeed: _max(a.maxSpeed, b.maxSpeed),
    avgSpeed: _speed(length, a, b),
    avgSlopeDeg: _slope(a, b),
    maxSlopeDeg: _max(a.maxSlopeDeg, b.maxSlopeDeg),
    featureId: main.featureId,
    featureName: main.featureName,
    featureIds: [
      ...a.featureIds,
      ...b.featureIds.skip(a.featureIds.lastOrNull == b.featureIds.firstOrNull ? 1 : 0),
    ],
    pistes: _onePiste(a.pistes, b.pistes),
  );
}

double? _max(double? a, double? b) => a == null || b == null ? a ?? b : math.max(a, b);

/// While moving, as in each of the two.
double? _speed(double lengthM, Segment a, Segment b) {
  var seconds = 0.0;
  for (final s in [a, b]) {
    final v = s.avgSpeed;
    if (v == null || v <= 0) return a.avgSpeed ?? b.avgSpeed;
    seconds += s.distanceM / v;
  }
  return seconds <= 0 ? null : lengthM / seconds;
}

double? _slope(Segment a, Segment b) {
  final x = a.avgSlopeDeg, y = b.avgSlopeDeg;
  final length = a.distanceM + b.distanceM;
  if (x == null || y == null || length <= 0) return x ?? y;
  return (x * a.distanceM + y * b.distanceM) / length;
}

/// A piste on which the break was is still skied only once.
List<PisteRide> _onePiste(List<PisteRide> a, List<PisteRide> b) {
  if (a.isEmpty || b.isEmpty || a.last.pisteId != b.first.pisteId) return [...a, ...b];
  final x = a.last, y = b.first;
  return [
    ...a.take(a.length - 1),
    PisteRide(
      pisteId: x.pisteId,
      difficulty: x.difficulty,
      distanceM: x.distanceM + y.distanceM,
      ref: x.ref,
      name: x.name,
      maxSpeed: _max(x.maxSpeed, y.maxSpeed),
    ),
    ...b.skip(1),
  ];
}
