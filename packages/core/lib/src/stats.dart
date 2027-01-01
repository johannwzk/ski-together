import 'dart:math' as math;
import 'dart:typed_data';

import 'heights.dart';
import 'models.dart';
import 'short_breaks.dart';
import 'steepness.dart';
import 'track_math.dart';
import 'track_profile.dart';

/// Totals of [segments] over [points].
///
/// Ski time and average speed count movement only; short stops on the piste go
/// to the rest time, so the three times always add up to the whole session.
/// Distance follows the slope. Climb and descent come from lifts and runs only,
/// because elevation noise during a long break is not vertical metres. Going down
/// on a lift is no descent: that is what somebody has skied.
TrackStats computeStats(List<TrackPoint> points, List<Segment> segments) {
  var runs = 0, lifts = 0;
  var skiM = 0.0, liftM = 0.0, up = 0.0, down = 0.0;
  var skiS = 0.0, liftS = 0.0, totalS = 0.0;
  var slopeSum = 0.0, slopeM = 0.0;
  double? maxSpeed, maxSlope;
  for (final s in segments) {
    final seconds = s.duration.inMilliseconds / 1000;
    totalS += seconds;
    if (s.kind == SegmentKind.rest) continue;
    if (!s.isRideDown) up += s.ascentM;
    if (s.kind == SegmentKind.lift) {
      lifts++;
      liftM += s.distanceM;
      liftS += seconds;
      continue;
    }
    runs++;
    down += s.descentM;
    skiM += s.distanceM;
    final avg = s.avgSpeed;
    skiS += avg == null || avg <= 0 ? seconds : math.min(seconds, s.distanceM / avg);
    maxSpeed = _max(maxSpeed, s.maxSpeed);
    maxSlope = _max(maxSlope, s.maxSlopeDeg);
    if (s.avgSlopeDeg != null) {
      slopeSum += s.avgSlopeDeg! * s.distanceM;
      slopeM += s.distanceM;
    }
  }
  final (low, high) = _eleRange(points);
  return TrackStats(
    runCount: runs,
    liftCount: lifts,
    skiDistanceM: skiM,
    liftDistanceM: liftM,
    skiTime: _duration(skiS),
    liftTime: _duration(liftS),
    restTime: _duration(totalS - skiS - liftS),
    ascentM: up,
    descentM: down,
    maxSpeed: maxSpeed,
    avgSkiSpeed: _average(skiM, skiS, maxSpeed),
    maxEle: high,
    minEle: low,
    maxSlopeDeg: maxSlope,
    avgSlopeDeg: slopeM > 0 ? slopeSum / slopeM : null,
    joined: _joined(segments),
  );
}

({int runs, Duration ski, Duration lift, Duration rest}) _joined(List<Segment> segments) {
  final all = joinShortBreaks(segments);
  Duration sum(SegmentKind kind) =>
      all.fold(Duration.zero, (sum, s) => s.kind == kind ? sum + s.duration : sum);
  return (
    runs: all.where((s) => s.kind == SegmentKind.run).length,
    ski: sum(SegmentKind.run),
    lift: sum(SegmentKind.lift),
    rest: sum(SegmentKind.rest),
  );
}

/// Never above [max]: phones measure speed over ground, but the length follows the
/// slope, so a steady run on a steep piste would be faster on average than ever.
double? _average(double lengthM, double seconds, double? max) {
  if (seconds <= 0) return null;
  final average = lengthM / seconds;
  return max == null ? average : math.min(average, max);
}

Duration _duration(double seconds) => Duration(milliseconds: (seconds * 1000).round());

double? _max(double? a, double? b) => a == null || (b != null && b > a) ? b : a;

/// Extremes of the median of three neighbours, so one bad value does not count.
/// Elevations of poor fixes only count when there are no others.
(double?, double?) _eleRange(List<TrackPoint> points, {bool poor = false}) {
  double? low, high, a, b;
  for (final p in points) {
    final c = p.ele;
    if (c == null || !c.isFinite || !poor && isPoorFix(p)) continue;
    if (a != null && b != null) {
      final m = math.max(math.min(a, b), math.min(math.max(a, b), c));
      low = low == null ? m : math.min(low, m);
      high = high == null ? m : math.max(high, m);
    }
    a = b;
    b = c;
  }
  return b == null && !poor ? _eleRange(points, poor: true) : (low ?? b, high ?? b);
}

/// Highest believable speed in m/s, or null without movement.
///
/// Uses the speed measured by the GPS chip when present. From positions alone
/// it is the best average over about ten seconds, which GPS jumps cannot fake.
double? robustMaxSpeed(List<TrackPoint> points) => maxSpeedOf(CleanTrack(points));

double? maxSpeedOf(CleanTrack track) {
  final v = track.speeds();
  final best = v.fold(0.0, math.max);
  return best > 0 ? best : null;
}

/// Everything a [Segment] knows about its stretch of [points].
Segment measureSegment(
  List<TrackPoint> points,
  SegmentKind kind,
  int from,
  int to, {
  Heights heights = Heights.none,
}) {
  final track = CleanTrack(points, from, to);
  final climb = track.climb();
  final max = maxSpeedOf(track);
  final isRun = kind == SegmentKind.run;
  final slope = isRun ? slopeOf(track, heights) : null;
  return Segment(
    kind: kind,
    startIndex: from,
    endIndex: to,
    start: points[from].time,
    end: points[to].time,
    distanceM: track.lengthM,
    ascentM: climb.up,
    descentM: climb.down,
    startEle: track.firstEle,
    endEle: track.lastEle,
    maxSpeed: max,
    avgSpeed: _average(track.lengthM, track.movingSeconds, max),
    avgSlopeDeg: slope?.avg,
    maxSlopeDeg: slope?.max,
  );
}

/// One point of a distance or time chart.
class ChartPoint {
  const ChartPoint({required this.distanceM, required this.elapsed, this.ele, this.speed});

  final double distanceM;
  final Duration elapsed;
  final double? ele;

  /// m/s.
  final double? speed;
}

/// Elevation and speed over the track, averaged down to at most [maxPoints].
List<ChartPoint> chartSeries(List<TrackPoint> points, {int maxPoints = 600}) =>
    TrackProfile(points).series(maxPoints: maxPoints);

/// The quickest stretch of a given length.
class FastestStretch {
  const FastestStretch({
    required this.lengthM,
    required this.speed,
    required this.startIndex,
    required this.endIndex,
  });

  final double lengthM;

  /// Average over the stretch, m/s.
  final double speed;

  /// Inclusive indexes into the point list.
  final int startIndex;
  final int endIndex;
}

/// Fastest [lengthM] metres anywhere in [points]; null when the track is
/// shorter. Pass the points of a run to leave out lifts and car rides.
FastestStretch? fastestStretch(List<TrackPoint> points, double lengthM) {
  if (lengthM <= 0) return null;
  final track = CleanTrack(points);
  final t = track.t, v = track.speeds();
  // Summing up believable speeds keeps a single misplaced fix from winning.
  final d = Float64List(track.length);
  for (var i = 1; i < track.length; i++) {
    d[i] = d[i - 1] + (t[i] - t[i - 1]) * (v[i - 1] + v[i]) / 2;
  }
  FastestStretch? best;
  for (var a = 0, b = 0, gapEnd = 0; b < track.length; b++) {
    // Where the recording has a hole nobody knows how fast it went.
    if (b > 0 && t[b] - t[b - 1] > 20) gapEnd = b;
    if (a < gapEnd) a = gapEnd;
    while (a + 1 < b && d[b] - d[a + 1] >= lengthM) {
      a++;
    }
    final length = d[b] - d[a];
    if (length < lengthM || t[b] <= t[a]) continue;
    // Cut the overhang at the start at the speed of its own step.
    final step = d[a + 1] - d[a];
    final over = step <= 0 ? 0.0 : (length - lengthM) / step * (t[a + 1] - t[a]);
    final seconds = t[b] - t[a] - over;
    if (seconds <= 0) continue;
    final speed = lengthM / seconds;
    if (best == null || speed > best.speed) {
      best = FastestStretch(
        lengthM: lengthM,
        speed: speed,
        startIndex: track.index[a],
        endIndex: track.index[b],
      );
    }
  }
  return best;
}
