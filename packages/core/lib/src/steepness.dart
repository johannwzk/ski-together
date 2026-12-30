import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';
import 'heights.dart';
import 'models.dart';
import 'ski_map.dart';
import 'track_math.dart';

/// Angles are measured over this horizontal distance. Shorter baselines show
/// GPS noise, longer ones hide the steep part of a slope.
const _baselineM = 50.0;
const _gridM = 10.0;

/// Steepness of the ground between two of its heights, positive downhill.
///
/// Measured straight from one to the other, so that turns do not make a slope
/// look flatter than it is. But never over less than half the [wayM] skied: in
/// a turn on the spot the two are next to each other, and heights are not that
/// exact.
///
/// This is on purpose not the steepest direction of the ground. On a road
/// across a slope that would be the steepness of the slope.
double groundSlopeDeg(double from, double to, {required double straightM, required double wayM}) =>
    math.atan2(from - to, math.max(straightM, wayM / 2)) * 180 / math.pi;

/// Slope under the skis right now in degrees, positive downhill. Null while
/// standing, with too few points or without elevation.
///
/// [recent] are the newest points in order, ideally the last 30 to 60 s. With
/// [heights] of the ground here the elevation of the phone does not matter.
double? liveSlopeDeg(List<TrackPoint> recent, {Heights heights = Heights.none}) {
  if (recent.length < 3) return null;
  var from = recent.length - 1;
  final newest = recent.last.time;
  while (from > 0 && newest.difference(recent[from - 1].time).inSeconds <= 60) {
    from--;
  }
  final track = CleanTrack(recent, from);
  final last = track.length - 1;
  if (last < 2 || track.moving[last] == 0) return null;
  final ground = _liveGround(track, heights);
  if (ground != null) return ground;

  // Fit a line through elevation over distance for the last stretch travelled.
  final baro = track.source[last].pressure != null && track.onlyGps[last] == 0;
  final reach = baro ? 35.0 : _baselineM;
  var x = 0.0, n = 0;
  var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
  for (var i = last; i >= 0; i--) {
    if (i < last) x += flatM(track.lat[i], track.lon[i], track.lat[i + 1], track.lon[i + 1]);
    final e = track.ele[i];
    if (!e.isNaN) {
      n++;
      sx += x;
      sy += e;
      sxx += x * x;
      sxy += x * e;
    }
    if (x >= reach && n >= 3) break;
  }
  final det = n * sxx - sx * sx;
  if (x < reach / 2 || n < 3 || det <= 0) return null;
  return degrees((n * sxy - sx * sy) / det, 1);
}

double? _liveGround(CleanTrack track, Heights heights) {
  final last = track.length - 1;
  final here = heights.at(track.lat[last], track.lon[last]);
  if (here == null) return null;
  var way = 0.0;
  for (var i = last - 1; i >= 0; i--) {
    way += flatM(track.lat[i], track.lon[i], track.lat[i + 1], track.lon[i + 1]);
    if (way < _baselineM) continue;
    final before = heights.at(track.lat[i], track.lon[i]);
    if (before == null) return null;
    final straight = flatM(track.lat[i], track.lon[i], track.lat[last], track.lon[last]);
    return groundSlopeDeg(before, here, straightM: straight, wayM: way);
  }
  return null;
}

/// Steepness along a piste.
class SlopeProfile {
  const SlopeProfile({
    required this.avgDeg,
    required this.maxDeg,
    required this.stepsDeg,
    required this.stepM,
  });

  final double avgDeg;
  final double maxDeg;

  /// Angle of each [stepM] metres along the piste, positive downhill.
  final List<double> stepsDeg;
  final double stepM;
}

/// Slope profile from the map's elevations; null when it has none.
SlopeProfile? pisteSlope(Piste piste) {
  var ele = piste.profile;
  var step = piste.profileStepM;
  if (ele.length < 2 || step <= 0) {
    if (piste.isArea) return null;
    step = 25;
    ele = _elevationsAlong(piste.line, step);
  }
  if (ele.length < 2) return null;

  final half = math.max(1, (_baselineM / 2 / step).round());
  final steps = [for (var i = 0; i + 1 < ele.length; i++) _stepAngle(ele, i, half, step)];
  return SlopeProfile(
    avgDeg: degrees(ele.first - ele.last, step * (ele.length - 1)),
    maxDeg: steps.reduce(math.max),
    stepsDeg: steps,
    stepM: step,
  );
}

/// Angle around the step from [i] to i+1, over a baseline of about 50 m.
double _stepAngle(List<double> ele, int i, int half, double step) {
  final wide = half > 1 ? half - 1 : 0;
  final a = math.max(0, i - wide), b = math.min(ele.length - 1, i + 1 + wide);
  return degrees(ele[a] - ele[b], (b - a) * step);
}

List<double> _elevationsAlong(List<GeoPoint> line, double step) {
  if (line.length < 2 || line.any((p) => p.ele == null)) return const [];
  final out = [line.first.ele!];
  var next = step, along = 0.0;
  for (var i = 0; i + 1 < line.length; i++) {
    final a = line[i], b = line[i + 1];
    final len = flatM(a.lat, a.lon, b.lat, b.lon);
    while (len > 0 && next <= along + len) {
      out.add(a.ele! + (b.ele! - a.ele!) * (next - along) / len);
      next += step;
    }
    along += len;
  }
  return out;
}

/// Average and steepest sustained slope of a run in degrees, on the ground along
/// the way that was skied. Where [heights] has none, the elevation of the phone
/// has to do.
({double? avg, double? max}) trackSlope(List<TrackPoint> run, {Heights heights = Heights.none}) =>
    slopeOf(CleanTrack(run), heights);

({double? avg, double? max}) slopeOf(CleanTrack track, Heights heights) {
  final grid = _byDistance(track, heights);
  final span = (_baselineM / _gridM).round();
  final angles = <double>[
    for (var i = 0; i + span < grid.length; i++) ?_angle(grid[i], grid[i + span]),
  ];
  final downhill = angles.where((a) => a > 0);
  if (downhill.isEmpty) return (avg: null, max: null);
  final avg = downhill.reduce((a, b) => a + b) / downhill.length;
  // The very highest value of a long run is nearly always noise.
  angles.sort();
  final max = angles[((angles.length - 1) * 0.98).floor()];
  return (avg: avg, max: math.max(max, avg));
}

/// A place of the track with the height of the ground and what the phone said.
typedef _Step = ({double lat, double lon, double? ground, double ele});

double? _angle(_Step a, _Step b) {
  if ((a.ground, b.ground) case (final from?, final to?)) {
    final straight = flatM(a.lat, a.lon, b.lat, b.lon);
    return groundSlopeDeg(from, to, straightM: straight, wayM: _baselineM);
  }
  final angle = degrees(a.ele - b.ele, _baselineM);
  return angle.isNaN ? null : angle;
}

/// Every 10 m of horizontal movement, the phone's elevation averaged over 30 m.
List<_Step> _byDistance(CleanTrack track, Heights heights) {
  final steps = <_Step>[];
  var along = 0.0, next = 0.0;
  for (var i = 1; i < track.length; i++) {
    final a = track.ele[i - 1], b = track.ele[i];
    if (track.moving[i] == 0 || heights.isEmpty && (a.isNaN || b.isNaN)) continue;
    final lat = track.lat[i - 1], lon = track.lon[i - 1];
    final len = flatM(lat, lon, track.lat[i], track.lon[i]);
    while (len > 0 && next <= along + len) {
      final part = (next - along) / len;
      final y = lat + (track.lat[i] - lat) * part, x = lon + (track.lon[i] - lon) * part;
      steps.add((lat: y, lon: x, ground: heights.at(y, x), ele: a + (b - a) * part));
      next += _gridM;
    }
    along += len;
  }
  return [
    for (final (i, s) in steps.indexed)
      (
        lat: s.lat,
        lon: s.lon,
        ground: s.ground,
        ele:
            (steps[math.max(0, i - 1)].ele + s.ele + steps[math.min(steps.length - 1, i + 1)].ele) /
            3,
      ),
  ];
}
