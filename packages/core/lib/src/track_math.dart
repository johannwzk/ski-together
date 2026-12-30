/// Cleaning and smoothing shared by detection, statistics and steepness.
/// Internal: not exported from the package.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';
import 'models.dart';

const _mPerDeg = math.pi / 180 * earthRadiusM;

/// Flat-earth distance; exact to well below GPS noise over the few kilometres
/// between two fixes, and much cheaper than the great-circle formula.
double flatM(double lat1, double lon1, double lat2, double lon2) {
  final dy = (lat2 - lat1) * _mPerDeg;
  final dx = (lon2 - lon1) * _mPerDeg * math.cos((lat1 + lat2) * math.pi / 360);
  return math.sqrt(dx * dx + dy * dy);
}

double secondsOf(DateTime t) => t.microsecondsSinceEpoch / 1e6;

double degrees(double rise, double run) => math.atan2(rise, run) * 180 / math.pi;

double? medianOf(Iterable<double> values) {
  final v = values.toList()..sort();
  if (v.isEmpty) return null;
  final m = v.length ~/ 2;
  return v.length.isOdd ? v[m] : (v[m - 1] + v[m]) / 2;
}

/// Whether the elevation of [p] is a guess: indoors and between walls it is off
/// by a hundred metres and more long before the position is hopeless.
bool isPoorFix(TrackPoint p) => (p.accuracy ?? 0) > 30;

/// Drops fixes that cannot be true: wrong order, hopeless accuracy, single
/// jumps, a stale position far away that lasts for one fix. A jump that lasts
/// (flight, GPS lost and found) passes.
class PointFilter {
  PointFilter(this.onPoint);

  final void Function(int index, TrackPoint point) onPoint;

  static const _maxSpeed = 45.0;
  static const _maxAccuracyM = 80.0;

  /// Further than this in one step is only believed once the next fix agrees.
  static const _farM = 1000.0;

  TrackPoint? _last;
  var _lastSpeed = 0.0;
  int? _heldIndex;
  TrackPoint? _held;
  var _heldCount = 0;

  static double _distance(TrackPoint a, TrackPoint b) => flatM(a.lat, a.lon, b.lat, b.lon);

  static double _speed(TrackPoint a, TrackPoint b) =>
      _distance(a, b) / math.max(1.0, b.time.difference(a.time).inMilliseconds / 1000);

  void add(int index, TrackPoint p) {
    if (!p.lat.isFinite || !p.lon.isFinite || (p.lat == 0 && p.lon == 0)) return;
    final last = _last;
    if (last == null) {
      if ((p.accuracy ?? 0) <= _maxAccuracyM) _accept(index, p, 0);
      return;
    }
    if (!p.time.isAfter((_held ?? last).time)) return;
    if ((p.accuracy ?? 0) > _maxAccuracyM && p.time.difference(last.time).inSeconds < 60) return;

    final limit = math.max(_maxSpeed, _lastSpeed * 1.5);
    final speed = _speed(last, p);
    final held = _held;
    if (speed <= limit) {
      if (held == null) {
        // Fast for the first time and far away: wait for the next fix.
        if (speed > 15 && speed > _lastSpeed * 2 && _distance(last, p) > _farM) {
          _hold(index, p);
          return;
        }
      } else if (_speed(last, held) <= limit && _distance(last, p) > _distance(last, held) / 4) {
        _accept(_heldIndex!, held, _speed(last, held));
      }
      _heldCount = 0;
      _held = null;
      _accept(index, p, speed);
      return;
    }
    if (held != null && (_speed(held, p) <= _maxSpeed || _heldCount >= 3)) {
      final heldSpeed = _speed(last, held);
      _accept(_heldIndex!, held, heldSpeed);
      _accept(index, p, _speed(held, p));
      _held = null;
      _heldCount = 0;
      return;
    }
    _hold(index, p);
  }

  void _hold(int index, TrackPoint p) {
    _held = p;
    _heldIndex = index;
    _heldCount++;
  }

  void _accept(int index, TrackPoint p, double speed) {
    _last = p;
    _lastSpeed = speed;
    onPoint(index, p);
  }
}

/// Compares barometer and GPS over the last minutes. A sensor that hangs or sits
/// in a tight case would turn a whole day in the mountains into a flat line.
class _PressureCheck {
  static const _everySeconds = 10.0;
  static const _maxSamples = 60;

  /// No GPS error lasts that long, grows that evenly and is that large.
  static const _clearM = 100.0, _clearSeconds = 60.0;

  /// A working sensor never repeats a value exactly while the person moves on,
  /// so little more than GPS noise is enough then.
  static const _hangingM = 15.0, _hangingSeconds = 30.0;

  /// Movement as the crow flies, so that a wandering fix indoors is none.
  static const _movedM = 100.0;

  final _samples = <({double t, double gps, double baro, double lat, double lon})>[];
  double? _pressure;
  double _sameSince = 0;

  void clear() => _samples.clear();

  /// True or false once the pressure is known to be good or bad. After bad,
  /// [since] is the time from which on it was.
  bool? judge(double t, TrackPoint p, double gps, double baro) {
    if (p.pressure != _pressure) {
      _pressure = p.pressure;
      _sameSince = t;
    }
    if (isPoorFix(p)) return null;
    if (_samples.isNotEmpty && t - _samples.last.t < _everySeconds) return null;
    if (_samples.length == _maxSamples) _samples.removeAt(0);
    _samples.add((t: t, gps: gps, baro: baro, lat: p.lat, lon: p.lon));

    for (var i = 0; i < _samples.length; i++) {
      if (!_disagreesSince(i)) continue;
      since = _samples[i].t;
      clear();
      return false;
    }
    for (final s in _samples.reversed) {
      final climb = gps - s.gps;
      if (climb.abs() < _clearM || !_moved(s.lat, s.lon, p, climb)) continue;
      final share = (baro - s.baro) / climb;
      if (share < 0.7 || share > 1.3) return null;
      return true;
    }
    return null;
  }

  double since = 0;

  static bool _moved(double lat, double lon, TrackPoint p, double climb) =>
      flatM(lat, lon, p.lat, p.lon) >= math.max(_movedM, climb.abs());

  bool _disagreesSince(int i) {
    final a = _samples[i], b = _samples.last;
    final climb = b.gps - a.gps, seconds = b.t - a.t;
    if (climb.abs() < _hangingM || seconds < _hangingSeconds) return false;
    if (flatM(a.lat, a.lon, b.lat, b.lon) < math.max(_movedM, climb.abs())) return false;
    if (a.t >= _sameSince) return true;
    if (climb.abs() < _clearM || seconds < _clearSeconds) return false;
    if ((b.baro - a.baro) / climb > 0.3) return false;
    // A GPS level that settles after a tunnel or station does so at once.
    double at(double part) => _samples.lastWhere((s) => s.t <= a.t + seconds * part).gps;
    final x = at(1 / 3), y = at(2 / 3);
    return [x - a.gps, y - x, b.gps - y].every((c) => c / climb > 0.15);
  }
}

/// One elevation per point from GPS and barometer. Pressure gives the precise
/// ups and downs; GPS slowly corrects the level, which drifts with the weather.
///
/// Without a barometer the level sometimes jumps by hundreds of metres on the
/// spot. That is no climb, so the result goes on without a step, and [jumped]
/// tells how far it is from the reported elevation since then.
///
/// Pressure that clearly contradicts the GPS is left out until both agree again.
///
/// Elevations of poor fixes do not count once there was a good one.
class ElevationFuser {
  /// With [badPressure], as found by an earlier fuser over the same points, a
  /// bad sensor is left out from the very start instead of when it is noticed.
  ElevationFuser({List<(double, double)>? badPressure})
    : badPressure = badPressure ?? [],
      _check = badPressure == null ? _PressureCheck() : null;

  static const _levelSeconds = 900.0;

  /// How fast the height catches up once a bad sensor is noticed.
  static const _catchUpSeconds = 20.0;

  /// Stretches with bad pressure so far, in seconds since the epoch.
  final List<(double, double)> badPressure;
  final _PressureCheck? _check;

  /// Whether the pressure of the latest point was left out as bad.
  bool get ignoresPressure => _ignores;
  var _ignores = false;

  double? _offset; // GPS minus barometric elevation
  double _fallback = 0; // fused minus GPS, for points without pressure
  double? _lastEle;
  double _lastTime = 0;
  var _jumps = 0;
  var _onTheSpot = false;
  var _hadGoodFix = false;

  // Where the latest value was first reported; some phones repeat it for minutes.
  var _lat = 0.0, _lon = 0.0;

  // The last value before a gap. The first one after it may still be old.
  ({double ele, double lat, double lon})? _beforeGap;
  double _gapEnd = 0, _newest = 0;

  double get jumped => _jumped;
  var _jumped = 0.0;

  double? add(TrackPoint p) {
    final t = secondsOf(p.time);
    var ele = p.ele;
    final previous = _lastEle;
    final poor = isPoorFix(p);
    if (ele != null && (!ele.isFinite || poor && _hadGoodFix)) ele = null;
    if (ele != null && !poor) _hadGoodFix = true;
    if (ele != null && previous != null) {
      // Some phones report 0 or nonsense while the fix is poor.
      final jump = (ele - previous).abs();
      if (t - _newest > 20) {
        _beforeGap = (ele: previous, lat: _lat, lon: _lon);
        _gapEnd = t;
      }
      // Lifts climb less than they move forward.
      final before = t - _gapEnd < 30 ? _beforeGap : null;
      // Once is enough: until the new level is believed, people move on.
      _onTheSpot =
          _jumps > 0 && _onTheSpot ||
          jump > 30 + flatM(_lat, _lon, p.lat, p.lon) &&
              (before == null ||
                  (ele - before.ele).abs() > 30 + flatM(before.lat, before.lon, p.lat, p.lon));
      if (jump > 30 && (_onTheSpot || jump > 15 * (t - _lastTime))) {
        if (++_jumps < 4) {
          ele = null;
        } else {
          _check?.clear();
          if (_onTheSpot && (_offset == null || _ignores)) _jumped += ele - previous;
        }
      }
    }
    _newest = t;
    double? fused;
    final baro = _barometric(p.pressure);
    if (baro != null) _judge(t, p, ele, baro);
    if (baro != null && !_ignores) {
      if (ele != null) {
        final offset = _offset;
        final dt = math.max(0.0, t - _lastTime);
        _offset = offset == null
            ? ele - baro - _jumped
            : offset + (ele - baro - _jumped - offset) * math.min(1.0, dt / _levelSeconds);
      }
      fused = baro + (_offset ?? 0);
      if (ele != null) _fallback = fused - ele + _jumped;
    } else if (ele != null) {
      if (_ignores && _check != null) _fallback *= math.exp((_lastTime - t) / _catchUpSeconds);
      fused = ele + _fallback - _jumped;
    }
    if (ele != null) {
      if (ele != previous) {
        _lat = p.lat;
        _lon = p.lon;
      }
      _lastEle = ele;
      _lastTime = t;
      _jumps = 0;
    }
    return fused;
  }

  static double? _barometric(double? hPa) => hPa != null && hPa > 300 && hPa < 1200
      ? 44330.0 * (1 - math.pow(hPa / 1013.25, 0.190263))
      : null;

  void _judge(double t, TrackPoint p, double? ele, double baro) {
    final check = _check;
    if (check == null) {
      _ignores = badPressure.any((b) => t >= b.$1 && t <= b.$2);
      return;
    }
    final good = ele == null ? null : check.judge(t, p, ele, baro);
    if (good == false && !_ignores) {
      _ignores = true;
      badPressure.add((check.since, t));
    } else if (good == true && _ignores) {
      _ignores = false;
      _offset = ele! + _fallback - _jumped - baro;
      check.clear();
    }
    if (_ignores) badPressure.last = (badPressure.last.$1, t);
  }
}

/// A stretch of track with bad fixes removed and noise smoothed.
class CleanTrack {
  CleanTrack(List<TrackPoint> points, [int from = 0, int? to]) {
    final idx = <int>[], pts = <TrackPoint>[];
    final filter = PointFilter((i, p) {
      idx.add(i);
      pts.add(p);
    });
    final end = to ?? points.length - 1;
    for (var i = from; i <= end; i++) {
      filter.add(i, points[i]);
    }
    _dropSpikes(idx, pts);
    final n = length = pts.length;
    index = idx;
    source = pts;
    t = Float64List(n);
    lat = Float64List(n);
    lon = Float64List(n);
    ele = Float64List(n);
    _jumped = Float64List(n);
    onlyGps = Uint8List(n);
    dist = Float64List(n);
    moving = Uint8List(n);
    if (n == 0) return;
    final t0 = secondsOf(pts.first.time);
    for (var i = 0; i < n; i++) {
      t[i] = secondsOf(pts[i].time) - t0;
    }
    _smoothPositions();
    _smoothElevation();
    _measure();
  }

  late final int length;

  /// Index of each kept point in the original list.
  late final List<int> index;
  late final List<TrackPoint> source;

  /// Seconds since the first point.
  late final Float64List t;
  late final Float64List lat, lon;

  /// Smoothed; NaN when the whole neighbourhood has no elevation. Good for
  /// differences; [eleAt] has the height above the sea.
  late final Float64List ele;
  late final Float64List _jumped;

  /// 1 where the elevation comes from the GPS, without a (working) barometer.
  late final Uint8List onlyGps;

  double eleAt(int i) => ele[i] + _jumped[i];

  /// Metres travelled along the slope up to each point, standing excluded.
  late final Float64List dist;

  /// 1 when the step ending at this point was movement rather than GPS jitter.
  late final Uint8List moving;

  /// Removes single fixes far off to the side, where the track jumps out and
  /// straight back. With a point every few seconds that is slow enough to pass
  /// [PointFilter], yet it would double the speed.
  static void _dropSpikes(List<int> idx, List<TrackPoint> pts) {
    var kept = 0;
    for (var i = 0; i < pts.length; i++) {
      if (kept > 0 && i + 1 < pts.length) {
        final a = pts[kept - 1], p = pts[i], b = pts[i + 1];
        final there = flatM(a.lat, a.lon, p.lat, p.lon);
        final back = flatM(p.lat, p.lon, b.lat, b.lon);
        if (there + back > 60 &&
            there + back > 60 + 2 * flatM(a.lat, a.lon, b.lat, b.lon) &&
            b.time.difference(a.time).inSeconds <= 20) {
          continue;
        }
      }
      pts[kept] = pts[i];
      idx[kept++] = idx[i];
    }
    pts.length = idx.length = kept;
  }

  /// Averages over ±2 s, which only touches dense (1 Hz) recordings. Their
  /// jitter would otherwise add up to kilometres.
  void _smoothPositions() {
    for (var i = 0, a = 0, b = 0; i < length; i++) {
      while (t[a] < t[i] - 2.2) {
        a++;
      }
      while (b + 1 < length && t[b + 1] <= t[i] + 2.2) {
        b++;
      }
      // Symmetric, so that the ends and gaps do not pull the point sideways.
      final r = math.min(i - a, b - i);
      var la = 0.0, lo = 0.0;
      for (var j = i - r; j <= i + r; j++) {
        la += source[j].lat;
        lo += source[j].lon;
      }
      lat[i] = la / (2 * r + 1);
      lon[i] = lo / (2 * r + 1);
    }
  }

  void _smoothElevation() {
    final raw = Float64List(length);
    var baro = false;
    void fuse(ElevationFuser fuser) {
      for (var i = 0; i < length; i++) {
        raw[i] = fuser.add(source[i]) ?? double.nan;
        _jumped[i] = fuser.jumped;
        baro = baro || source[i].pressure != null;
        onlyGps[i] = fuser.ignoresPressure ? 1 : 0;
      }
    }

    final fuser = ElevationFuser();
    fuse(fuser);
    if (fuser.badPressure.isNotEmpty) fuse(ElevationFuser(badPressure: fuser.badPressure));
    if (!baro) onlyGps.fillRange(0, length, 1);
    // Local line fit: unlike a plain mean it does not flatten the ends.
    for (var i = 0, a = 0; i < length; i++) {
      final half = onlyGps[i] == 1 ? 9.0 : 3.0;
      while (a > 0 && t[a - 1] >= t[i] - half) {
        a--;
      }
      while (t[a] < t[i] - half) {
        a++;
      }
      var n = 0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
      for (var j = a; j < length && t[j] <= t[i] + half; j++) {
        if (raw[j].isNaN) continue;
        final x = t[j] - t[i];
        n++;
        sx += x;
        sy += raw[j];
        sxx += x * x;
        sxy += x * raw[j];
      }
      if (n == 0) {
        ele[i] = double.nan;
        continue;
      }
      final det = n * sxx - sx * sx;
      ele[i] = det < 1e-6 ? sy / n : (sy * sxx - sx * sxy) / det;
    }
  }

  void _measure() {
    for (var i = 1, a = 0, b = 0; i < length; i++) {
      final dt = t[i] - t[i - 1];
      var step = flatM(lat[i - 1], lon[i - 1], lat[i], lon[i]);
      bool moves;
      if (dt > 20) {
        moves = step / dt > 0.7;
      } else {
        while (t[a] < t[i - 1] - 4) {
          a++;
        }
        if (b < i) b = i;
        while (b + 1 < length && t[b + 1] <= t[i] + 4) {
          b++;
        }
        final net = flatM(lat[a], lon[a], lat[b], lon[b]) / (t[b] - t[a]);
        moves = net > 0.6 || step / dt > 2;
      }
      if (!moves) {
        dist[i] = dist[i - 1];
        continue;
      }
      moving[i] = 1;
      // The GPS chip measures speed far better than positions show it.
      final v0 = source[i - 1].speed, v1 = source[i].speed;
      if (dt <= 5 && v0 != null && v1 != null) {
        final byChip = (v0 + v1) / 2 * dt;
        if ((byChip - step).abs() < 10 + step) step = byChip;
      }
      final rise = ele[i] - ele[i - 1];
      dist[i] = dist[i - 1] + (rise.isNaN ? step : math.sqrt(step * step + rise * rise));
    }
  }

  double get lengthM => length == 0 ? 0 : dist[length - 1];

  double get movingSeconds {
    var sum = 0.0;
    for (var i = 1; i < length; i++) {
      if (moving[i] == 1) sum += t[i] - t[i - 1];
    }
    return sum;
  }

  /// Sums of ups and downs, counting only changes of at least [threshold]
  /// metres so that elevation noise does not pile up.
  ({double up, double down}) climb({double threshold = 4}) {
    var up = 0.0, down = 0.0;
    double? low, high; // extremes since the last counted change
    var rising = 0;
    for (var i = 0; i < length; i++) {
      final e = ele[i];
      if (e.isNaN) continue;
      if (low == null || high == null) {
        low = high = e;
        continue;
      }
      if (rising >= 0 && e > high) {
        if (rising > 0) up += e - high;
        high = e;
      }
      if (rising <= 0 && e < low) {
        if (rising < 0) down += low - e;
        low = e;
      }
      if (rising <= 0 && e - low >= threshold) {
        up += e - low;
        rising = 1;
        high = e;
      } else if (rising >= 0 && high - e >= threshold) {
        down += high - e;
        rising = -1;
        low = e;
      }
    }
    return (up: up, down: down);
  }

  double? get firstEle => _known(0, 1);
  double? get lastEle => _known(length - 1, -1);

  double? _known(int from, int step) {
    for (var i = from; i >= 0 && i < length; i += step) {
      if (!ele[i].isNaN) return eleAt(i);
    }
    return null;
  }

  /// Believable speed at every point, m/s.
  ///
  /// Positions alone are averaged over at least [seconds] and three steps: one
  /// late or misplaced fix makes a single step look 30 % too fast.
  Float64List speeds({double seconds = 8}) {
    final v = Float64List(length);
    final path = _believablePath();
    for (var i = 0; i < length; i++) {
      var a = i, b = i;
      while (b - a < 3 || t[b] - t[a] < seconds) {
        final canLeft = a > 0 && t[a] - t[a - 1] <= 20;
        final canRight = b + 1 < length && t[b + 1] - t[b] <= 20;
        if (!canLeft && !canRight) break;
        if (canRight && (!canLeft || t[b + 1] - t[i] <= t[i] - t[a - 1])) {
          b++;
        } else {
          a--;
        }
      }
      final byPosition = b > a ? (path[b] - path[a]) / (t[b] - t[a]) : 0.0;
      v[i] = byPosition;
      final own = source[i].speed;
      if (own == null || own < 0) continue;
      // A chip's rare spikes last one sample.
      final left = i > 0 ? source[i - 1].speed ?? own : own;
      final right = i + 1 < length ? source[i + 1].speed ?? own : own;
      final chip = math.max(math.min(left, right), math.min(math.max(left, right), own));
      var shown = 0.0;
      for (var j = a + 1; j <= b; j++) {
        shown += flatM(lat[j - 1], lon[j - 1], lat[j], lon[j]);
      }
      final plausible = b == a || chip <= shown / (t[b] - t[a]) * 1.4 + 4;
      if (plausible) v[i] = chip;
    }
    return v;
  }

  /// [dist] with every step limited by the ones around it: nobody goes twice as
  /// fast for a single step, but a misplaced fix looks like that.
  Float64List _believablePath() {
    final out = Float64List(length);
    double speedOf(int i) => (dist[i] - dist[i - 1]) / math.max(0.5, t[i] - t[i - 1]);
    for (var i = 1; i < length; i++) {
      final around = [
        for (var j = math.max(1, i - 2); j <= math.min(length - 1, i + 2); j++) speedOf(j),
      ];
      final limit = medianOf(around)! * 1.6 + 2;
      final step = dist[i] - dist[i - 1];
      out[i] = out[i - 1] + (speedOf(i) > limit ? limit * (t[i] - t[i - 1]) : step);
    }
    return out;
  }
}
