import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

import '../format.dart';
import 'demo_map.dart';

/// One part of an invented day.
class DemoLeg {
  const DemoLeg.lift(String id) : kind = SegmentKind.lift, ids = const [], liftId = id, seconds = 0;
  const DemoLeg.run(this.ids) : kind = SegmentKind.run, liftId = null, seconds = 0;
  const DemoLeg.rest(int minutes)
    : kind = SegmentKind.rest,
      ids = const [],
      liftId = null,
      seconds = minutes * 60;

  final SegmentKind kind;

  /// Pistes skied one after the other.
  final List<String> ids;
  final String? liftId;
  final int seconds;
}

/// Simulates skiing the given legs: faster where it is steep, slower in turns.
class DemoTrip {
  DemoTrip(List<DemoLeg> legs, DateTime start, {this.pace = 1, this.stepS = 1, int seed = 1})
    : _random = math.Random(seed) {
    _time = start.toUtc();
    for (final leg in legs) {
      final first = points.isEmpty ? 0 : points.length - 1;
      switch (leg.kind) {
        case SegmentKind.lift:
          final lift = demoSkiMap.liftById[leg.liftId]!;
          _ride(lift);
        case SegmentKind.run:
          _ski([for (final id in leg.ids) demoSkiMap.pisteById[id]!]);
        case SegmentKind.rest:
          _rest(leg.seconds);
      }
      _bounds.add((leg: leg, first: first, last: points.length - 1));
    }
  }

  final double pace;
  final int stepS;
  final math.Random _random;
  final List<TrackPoint> points = [];
  final List<({DemoLeg leg, int first, int last})> _bounds = [];
  late DateTime _time;

  void _add(GeoPoint p, double speed) {
    points.add(
      TrackPoint(
        time: _time,
        lat: p.lat,
        lon: p.lon,
        ele: p.ele,
        speed: speed,
        accuracy: 4 + _random.nextDouble() * 3,
      ),
    );
    _time = _time.add(Duration(seconds: stepS));
  }

  void _ride(Lift lift) {
    final speed = lineLengthM(lift.line) / demoRideSeconds(lift);
    _follow(lift.line, (_, _) => speed, weaveM: 0);
  }

  void _ski(List<Piste> pistes) {
    final line = [
      // A run starts where the lift ended.
      if (points.isNotEmpty) points.last.geo,
      for (final p in pistes) ...p.line,
    ];
    final phase = _random.nextDouble() * 6;
    final mood = 0.9 + _random.nextDouble() * 0.2;
    _follow(line, (slope, along) {
      final rhythm = 0.82 + 0.18 * math.sin(along / 170 + phase);
      final base = 5 + 46 * math.sin(math.max(0, slope));
      return base.clamp(3.0, 23.0) * rhythm * mood * pace;
    }, weaveM: 7);
  }

  void _rest(int seconds) {
    final at = points.last.geo;
    for (var s = 0; s < seconds; s += stepS) {
      _add(at, 0);
    }
  }

  void _follow(
    List<GeoPoint> line,
    double Function(double slope, double along) target, {
    required double weaveM,
  }) {
    final total = lineLengthM(line);
    var along = 0.0, speed = 1.5, i = 0, before = 0.0;
    while (along < total) {
      while (i + 2 < line.length && along - before > distanceM(line[i], line[i + 1])) {
        before += distanceM(line[i], line[i + 1]);
        i++;
      }
      final a = line[i], b = line[i + 1];
      final len = math.max(0.1, distanceM(a, b));
      final t = ((along - before) / len).clamp(0.0, 1.0);
      final slope = math.atan2(a.ele! - b.ele!, len);
      final want = target(slope, along);
      speed += (want - speed) * math.min(1, 0.14 * stepS);
      final off = weaveM * math.sin(along / 11) / 111320;
      _add(
        GeoPoint(
          a.lat + (b.lat - a.lat) * t + off,
          a.lon + (b.lon - a.lon) * t + off,
          a.ele! + (b.ele! - a.ele!) * t,
        ),
        speed,
      );
      along += speed * stepS;
    }
  }

  /// Index of the point at [fraction] of leg [leg].
  int indexIn(int leg, double fraction) {
    final b = _bounds[leg];
    return b.first + ((b.last - b.first) * fraction).round();
  }

  /// Segments up to and including point [index].
  List<Segment> segmentsUntil(int index) => [
    for (final b in _bounds)
      if (b.first < index) _segment(b.leg, b.first, math.min(b.last, index)),
  ];

  late final List<Segment> segments = segmentsUntil(points.length - 1);

  /// The same trip shifted so that point [index] falls on [time].
  DemoTrip.aligned(DemoTrip trip, int index, DateTime time)
    : pace = trip.pace,
      stepS = trip.stepS,
      _random = trip._random {
    final shift = time.toUtc().difference(trip.points[index].time);
    points.addAll(
      trip.points.map(
        (p) => TrackPoint(
          time: p.time.add(shift),
          lat: p.lat,
          lon: p.lon,
          ele: p.ele,
          speed: p.speed,
          accuracy: p.accuracy,
        ),
      ),
    );
    _bounds.addAll(trip._bounds);
  }

  Segment _segment(DemoLeg leg, int first, int last) {
    final part = points.sublist(first, last + 1);
    var dist = 0.0, up = 0.0, down = 0.0;
    for (var i = 1; i < part.length; i++) {
      final rise = part[i].ele! - part[i - 1].ele!;
      dist += distanceM(part[i - 1].geo, part[i].geo);
      rise > 0 ? up += rise : down -= rise;
    }
    final seconds = part.last.time.difference(part.first.time).inSeconds;
    final resting = leg.kind == SegmentKind.rest;
    final slope = leg.kind == SegmentKind.run ? trackSlope(part) : null;
    final id = leg.liftId ?? leg.ids.firstOrNull;
    return Segment(
      kind: leg.kind,
      startIndex: first,
      endIndex: last,
      start: part.first.time,
      end: part.last.time,
      distanceM: dist,
      ascentM: up,
      descentM: down,
      startEle: part.first.ele,
      endEle: part.last.ele,
      maxSpeed: resting ? null : part.fold(0.0, (m, p) => math.max(m!, p.speed!)),
      avgSpeed: resting || seconds == 0 ? null : dist / seconds,
      avgSlopeDeg: slope?.avg,
      maxSlopeDeg: slope?.max,
      featureId: id,
      featureName: demoSkiMap.featureTitle(id),
      featureIds: leg.ids,
    );
  }
}
