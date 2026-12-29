import 'dart:math' as math;

import 'geo.dart';
import 'matching.dart';
import 'models.dart';
import 'network.dart';
import 'ski_map.dart';

/// How long one run took, and how long a relaxed skier takes for the same way.
typedef RunPace = ({double seconds, double relaxedSeconds});

/// Slowest and fastest pace that can be learned or sent.
const minPace = 0.5, maxPace = 2.0;

/// Measures the runs of a session against the pistes they followed. Runs that
/// are too short or mostly off the pistes of [map] are left out.
///
/// Worth storing with a session: [learnPace] then needs neither points nor map.
List<RunPace> measureRuns(List<Segment> segments, List<TrackPoint> points, SkiMap map) {
  // Straight steps, as turns and GPS noise are no way made along the piste, and
  // long ones to keep the noise of the height out of the slope.
  const stepM = 100.0, shortestM = 300.0;
  final paces = <RunPace>[];
  for (final run in segments) {
    if (run.kind != SegmentKind.run) continue;
    var seconds = 0.0, relaxed = 0.0, onPisteM = 0.0, allM = 0.0;
    var from = run.startIndex;
    for (var i = run.startIndex + 1; i <= run.endIndex; i++) {
      final metres = distanceM(points[from].geo, points[i].geo);
      if (metres < stepM && i < run.endIndex) continue;
      final a = points[from], b = points[i], middle = points[(from + i) ~/ 2];
      allM += metres;
      final difficulty = _difficultyAt(middle.geo, map);
      if (difficulty != null && metres > 0) {
        final fall = a.ele == null || b.ele == null ? null : a.ele! - b.ele!;
        relaxed += relaxedSkiSeconds(difficulty, metres, fall == null ? 1 : fall / metres);
        seconds += b.time.difference(a.time).inMilliseconds / 1000;
        onPisteM += metres;
      }
      from = i;
    }
    if (onPisteM < shortestM || onPisteM < 0.6 * allM || seconds <= 0) continue;
    paces.add((seconds: seconds, relaxedSeconds: relaxed));
  }
  return paces;
}

Difficulty? _difficultyAt(GeoPoint p, SkiMap map) => nearestPiste(p, map, maxM: 40)?.difficulty;

/// The [SkierProfile.speedFactor] of someone with these runs, 1 without any.
///
/// The median decides, so that a lunch counted into a run or a race down the
/// valley changes little. It is trusted more the more there was to ski.
double learnPace(Iterable<RunPace> runs) {
  final paces = [
    for (final r in runs)
      if (r.seconds > 0 && r.relaxedSeconds > 0)
        (pace: r.relaxedSeconds / r.seconds, weight: r.relaxedSeconds),
  ]..sort((a, b) => a.pace.compareTo(b.pace));
  if (paces.length < 3) return 1;
  final total = paces.fold(0.0, (sum, p) => sum + p.weight);

  var passed = 0.0;
  final median = paces.firstWhere((p) => (passed += p.weight) >= total / 2).pace;
  // The first twenty minutes of skiing count half.
  const priorSeconds = 20 * 60;
  final trust = total / (total + priorSeconds);
  return math.exp(trust * math.log(median)).clamp(minPace, maxPace);
}
