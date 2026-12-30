import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';
import 'heights.dart';
import 'models.dart';
import 'stats.dart';
import 'steepness.dart';
import 'track_math.dart';

/// What a track says about one moment.
class TrackMoment {
  const TrackMoment({
    required this.time,
    required this.geo,
    required this.distanceM,
    required this.speed,
    this.ele,
    this.slopeDeg,
  });

  final DateTime time;
  final GeoPoint geo;

  /// Metres travelled since the start of the track.
  final double distanceM;

  /// m/s.
  final double speed;
  final double? ele;

  /// Steepness in degrees, positive downhill; null while standing.
  final double? slopeDeg;
}

/// A recorded track, cleaned and measured once. After that any moment of it is
/// looked up in no time, however long the day was.
///
/// Moments are given in seconds since [start]. Without a believable point
/// ([length] 0) there is no start and no moment to ask for.
class TrackProfile {
  /// [heights] of the ground make the [slopes] right where the phone's elevation
  /// is not.
  TrackProfile(List<TrackPoint> points, {Heights heights = Heights.none})
    : _track = CleanTrack(points) {
    speeds = _track.speeds();
    slopes = _slopes(heights);
  }

  final CleanTrack _track;

  /// Number of believable points.
  int get length => _track.length;
  DateTime get start => _track.source.first.time;
  double get seconds => length == 0 ? 0 : _track.t[length - 1];

  /// Seconds since [start] at each point.
  Float64List get times => _track.t;

  /// m/s at each point.
  late final Float64List speeds;

  /// Degrees at each point, positive downhill; NaN while standing.
  late final Float64List slopes;

  GeoPoint geo(int i) => GeoPoint(_track.lat[i], _track.lon[i]);

  double secondsAt(DateTime time) => time.difference(start).inMilliseconds / 1000;

  /// The last point that is not later than [seconds].
  int indexAt(double seconds) {
    var lo = 0, hi = length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      _track.t[mid] <= seconds ? lo = mid : hi = mid - 1;
    }
    return lo;
  }

  /// The moment [seconds] after [start], between two points if need be.
  TrackMoment at(double seconds) {
    final track = _track;
    final i = indexAt(seconds), next = math.min(i + 1, length - 1);
    final step = track.t[next] - track.t[i];
    final part = step <= 0 ? 0.0 : ((seconds - track.t[i]) / step).clamp(0.0, 1.0);
    double between(double a, double b) => a + (b - a) * part;
    double? known(double a, double b) {
      final v = a.isNaN || b.isNaN ? (part < 0.5 ? a : b) : between(a, b);
      return v.isNaN ? null : v;
    }

    return TrackMoment(
      time: start.add(Duration(milliseconds: (between(track.t[i], track.t[next]) * 1000).round())),
      geo: GeoPoint(between(track.lat[i], track.lat[next]), between(track.lon[i], track.lon[next])),
      distanceM: between(track.dist[i], track.dist[next]),
      speed: between(speeds[i], speeds[next]),
      ele: known(track.eleAt(i), track.eleAt(next)),
      slopeDeg: known(slopes[i], slopes[next]),
    );
  }

  /// When [distanceM] metres were travelled, in seconds.
  double secondsAtDistance(double distanceM) {
    final dist = _track.dist;
    var lo = 0, hi = length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      dist[mid] < distanceM ? lo = mid + 1 : hi = mid;
    }
    if (lo == 0) return _track.t[0];
    final step = dist[lo] - dist[lo - 1];
    final part = step <= 0 ? 1.0 : ((distanceM - dist[lo - 1]) / step).clamp(0.0, 1.0);
    return _track.t[lo - 1] + (_track.t[lo] - _track.t[lo - 1]) * part;
  }

  /// Elevation and speed between two moments, averaged down to at most
  /// [maxPoints]. Counts distance and time from the first of them.
  List<ChartPoint> series({double from = 0, double? to, int maxPoints = 600}) {
    if (length == 0 || maxPoints < 1) return const [];
    final first = indexAt(from), last = to == null ? length - 1 : indexAt(to);
    final n = last - first + 1;
    final count = math.min(n, maxPoints);
    return [
      for (var k = 0; k < count; k++)
        _bucket(first, first + k * n ~/ count, first + (k + 1) * n ~/ count, k, count),
    ];
  }

  ChartPoint _bucket(int first, int from, int to, int k, int count) {
    var v = 0.0, ele = 0.0, known = 0;
    for (var i = from; i < to; i++) {
      v += speeds[i];
      if (_track.ele[i].isNaN) continue;
      ele += _track.eleAt(i);
      known++;
    }
    // The first and last point keep their place so the chart spans everything.
    final at = k == 0 ? from : (k == count - 1 ? to - 1 : (from + to - 1) ~/ 2);
    return ChartPoint(
      distanceM: _track.dist[at] - _track.dist[first],
      elapsed: Duration(milliseconds: ((_track.t[at] - _track.t[first]) * 1000).round()),
      ele: known == 0 ? null : ele / known,
      speed: v / (to - from),
    );
  }

  /// Over about 50 m around each point, like all angles in the app.
  Float64List _slopes(Heights heights) {
    final dist = _track.dist, ele = _track.ele, lat = _track.lat, lon = _track.lon;
    final ground = [
      if (!heights.isEmpty)
        for (var i = 0; i < length; i++) heights.at(lat[i], lon[i]),
    ];
    final out = Float64List(length);
    for (var i = 0, a = 0, b = 0; i < length; i++) {
      while (a < i && dist[i] - dist[a] > 25) {
        a++;
      }
      if (b < i) b = i;
      while (b + 1 < length && dist[b] - dist[i] < 25) {
        b++;
      }
      final far = dist[b] - dist[a];
      final rise = ele[a] - ele[b];
      double angle() {
        if (ground.isNotEmpty) {
          if ((ground[a], ground[b]) case (final from?, final to?)) {
            final straight = flatM(lat[a], lon[a], lat[b], lon[b]);
            return groundSlopeDeg(from, to, straightM: straight, wayM: far);
          }
        }
        return math.asin((rise / far).clamp(-1.0, 1.0)) * 180 / math.pi;
      }

      final still = _track.moving[i] == 0 && (i + 1 == length || _track.moving[i + 1] == 0);
      out[i] = still || far < 12 ? double.nan : angle();
    }
    return out;
  }
}
