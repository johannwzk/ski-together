import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../strings.dart';
import 'day_track.dart';

/// The top speed of a day, or its fastest 100 m, 500 m or 1 km, and where that was.
class FastStretch {
  const FastStretch({
    required this.speed,
    required this.from,
    required this.to,
    required this.at,
    this.lengthM,
  });

  /// Null for the top speed, which belongs to a moment.
  final double? lengthM;

  /// m/s.
  final double speed;

  /// What the map shows of the day, as moments of its profile.
  final double from, to;

  /// Where the dot goes.
  final double at;

  String get title => switch (lengthM) {
    null => S.maxSpeed,
    1000 => S.over('1 km'),
    final m => S.over('${m.round()} m'),
  };

  /// "10:42 · 57 s".
  String when(Fmt fmt, DayTrack day) {
    final time = fmt.time(day.profile.at(at).time);
    if (lengthM == null) return time;
    return facts([time, '${fmt.exact(Duration(seconds: (to - from).round()))}']);
  }
}

/// The top speed and the fastest stretches of the runs of [day]. Those longer than
/// every run are left out.
List<FastStretch> fastStretches(DayTrack day) => [
  ?topSpeed(day),
  for (final length in const [100.0, 500.0, 1000.0]) ?_fastest(day, length),
];

/// Where the top speed was reached, with about [_around] metres before and after it.
FastStretch? topSpeed(DayTrack day) {
  int? best;
  for (final (i, s) in day.segments.indexed) {
    if (s.kind != SegmentKind.run) continue;
    if ((s.maxSpeed ?? 0) > (best == null ? 0 : day.segments[best].maxSpeed!)) best = i;
  }
  final track = day.profile;
  if (best == null || track.length < 2) return null;
  final from = day.startOf(best), to = day.endOf(best);
  var top = track.indexAt(from);
  for (var i = top; i <= track.indexAt(to); i++) {
    if (track.speeds[i] > track.speeds[top]) top = i;
  }
  // The first sample may lie just before the run.
  final at = track.times[top].clamp(from, to), distance = track.at(at).distanceM;
  return FastStretch(
    speed: day.segments[best].maxSpeed!,
    from: track.secondsAtDistance(distance - _around).clamp(from, at),
    to: track.secondsAtDistance(distance + _around).clamp(at, to),
    at: at,
  );
}

const _around = 60.0;

FastStretch? _fastest(DayTrack day, double lengthM) {
  FastStretch? best;
  for (final s in day.segments) {
    if (s.kind != SegmentKind.run || s.distanceM < lengthM) continue;
    final run = day.points.sublist(s.startIndex, s.endIndex + 1);
    final found = fastestStretch(run, lengthM);
    if (found == null || found.speed <= (best?.speed ?? 0)) continue;
    final to = day.profile.secondsAt(run[found.endIndex].time);
    final from = to - lengthM / found.speed;
    best = FastStretch(lengthM: lengthM, speed: found.speed, from: from, to: to, at: from);
  }
  return best;
}
