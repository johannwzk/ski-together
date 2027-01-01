/// JSON forms of the core types that are stored in the database or passed
/// between the recorder and the screens.
library;

import 'package:ski_core/ski_core.dart';

typedef Json = Map<String, Object?>;

double? _d(Object? v) => (v as num?)?.toDouble();
Duration _s(Object? v) => Duration(milliseconds: (v as num? ?? 0).toInt());
DateTime utc(Object? ms) => DateTime.fromMillisecondsSinceEpoch((ms! as num).toInt(), isUtc: true);
Json _clean(Json m) => m..removeWhere((_, v) => v == null);

Json statsToJson(TrackStats s) => _clean({
  'runs': s.runCount,
  'lifts': s.liftCount,
  'skiM': s.skiDistanceM,
  'liftM': s.liftDistanceM,
  'skiMs': s.skiTime.inMilliseconds,
  'liftMs': s.liftTime.inMilliseconds,
  'restMs': s.restTime.inMilliseconds,
  'up': s.ascentM,
  'down': s.descentM,
  'max': s.maxSpeed,
  'avg': s.avgSkiSpeed,
  'top': s.maxEle,
  'low': s.minEle,
  'maxSlope': s.maxSlopeDeg,
  'avgSlope': s.avgSlopeDeg,
  if (s.joined case final j?)
    'joined': {
      'runs': j.runs,
      'skiMs': j.ski.inMilliseconds,
      'liftMs': j.lift.inMilliseconds,
      'restMs': j.rest.inMilliseconds,
    },
});

TrackStats statsFromJson(Json j) => TrackStats(
  runCount: (j['runs'] as num? ?? 0).toInt(),
  liftCount: (j['lifts'] as num? ?? 0).toInt(),
  skiDistanceM: _d(j['skiM']) ?? 0,
  liftDistanceM: _d(j['liftM']) ?? 0,
  skiTime: _s(j['skiMs']),
  liftTime: _s(j['liftMs']),
  restTime: _s(j['restMs']),
  ascentM: _d(j['up']) ?? 0,
  descentM: _d(j['down']) ?? 0,
  maxSpeed: _d(j['max']),
  avgSkiSpeed: _d(j['avg']),
  maxEle: _d(j['top']),
  minEle: _d(j['low']),
  maxSlopeDeg: _d(j['maxSlope']),
  avgSlopeDeg: _d(j['avgSlope']),
  joined: switch (j['joined']) {
    {'runs': final int runs, 'skiMs': final ski, 'liftMs': final lift, 'restMs': final rest} => (
      runs: runs,
      ski: _s(ski),
      lift: _s(lift),
      rest: _s(rest),
    ),
    _ => null,
  },
);

Json segmentToJson(Segment s) => _clean({
  'kind': s.kind.name,
  'i0': s.startIndex,
  'i1': s.endIndex,
  't0': s.start.millisecondsSinceEpoch,
  't1': s.end.millisecondsSinceEpoch,
  'm': s.distanceM,
  'up': s.ascentM,
  'down': s.descentM,
  'e0': s.startEle,
  'e1': s.endEle,
  'max': s.maxSpeed,
  'avg': s.avgSpeed,
  'slope': s.avgSlopeDeg,
  'maxSlope': s.maxSlopeDeg,
  'id': s.featureId,
  'name': s.featureName,
  if (s.featureIds.isNotEmpty) 'ids': s.featureIds,
  if (s.pistes.isNotEmpty) 'pistes': [for (final p in s.pistes) _rideToJson(p)],
});

Json _rideToJson(PisteRide r) => _clean({
  'id': r.pisteId,
  'kind': r.difficulty.name,
  'm': r.distanceM,
  'ref': r.ref,
  'name': r.name,
  'max': r.maxSpeed,
});

PisteRide _rideFromJson(Json j) => PisteRide(
  pisteId: j['id']! as String,
  difficulty: Difficulty.parse(j['kind'] as String?),
  distanceM: _d(j['m'])!,
  ref: j['ref'] as String?,
  name: j['name'] as String?,
  maxSpeed: _d(j['max']),
);

Segment segmentFromJson(Json j) => Segment(
  kind: SegmentKind.values.byName(j['kind']! as String),
  startIndex: (j['i0']! as num).toInt(),
  endIndex: (j['i1']! as num).toInt(),
  start: utc(j['t0']),
  end: utc(j['t1']),
  distanceM: _d(j['m'])!,
  ascentM: _d(j['up'])!,
  descentM: _d(j['down'])!,
  startEle: _d(j['e0']),
  endEle: _d(j['e1']),
  maxSpeed: _d(j['max']),
  avgSpeed: _d(j['avg']),
  avgSlopeDeg: _d(j['slope']),
  maxSlopeDeg: _d(j['maxSlope']),
  featureId: j['id'] as String?,
  featureName: j['name'] as String?,
  featureIds: [...?(j['ids'] as List?)?.cast<String>()],
  pistes: [for (final r in j['pistes'] as List? ?? const []) _rideFromJson((r as Map).cast())],
);

Json pointToJson(TrackPoint p) => _clean({
  't': p.time.millisecondsSinceEpoch,
  'lat': p.lat,
  'lon': p.lon,
  'ele': p.ele,
  'v': p.speed,
  'acc': p.accuracy,
  'hpa': p.pressure,
});

TrackPoint pointFromJson(Json j) => TrackPoint(
  time: utc(j['t']),
  lat: _d(j['lat'])!,
  lon: _d(j['lon'])!,
  ele: _d(j['ele']),
  speed: _d(j['v']),
  accuracy: _d(j['acc']),
  pressure: _d(j['hpa']),
);
