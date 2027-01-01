import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';
import 'heights.dart';
import 'lift_times.dart' show typicalLiftSpeed;
import 'matching.dart';
import 'models.dart';
import 'protocol.dart' show ActivityKind;
import 'ski_map.dart';
import 'spatial.dart';
import 'stats.dart';
import 'track_math.dart';

/// Splits a whole track into lifts, runs and rests.
///
/// Neighbouring segments share their boundary point, so together they cover the
/// track from the first to the last point without a hole. Movement decides; [map]
/// adds names and tells a ride down on a lift from a run.
List<Segment> segmentTrack(List<TrackPoint> points, {SkiMap? map}) {
  final live = LiveSegmenter._offline(map);
  points.forEach(live.add);
  return live.segments;
}

/// Splits a track into lifts, runs and rests while it is being recorded.
///
/// How it works: points are averaged into nodes of about 4 s. Every step between
/// two nodes gets a cost for each kind of movement, from horizontal and vertical
/// speed around it, and the cheapest sequence wins (Viterbi). Changing the kind
/// costs extra, so noise does not make it flicker. Rules about whole blocks then
/// turn that sequence into segments: a real lift gains height, a short stop
/// belongs to the run, a long one is a rest.
///
/// The newest steps are only provisional because they lack the seconds that
/// follow. To keep the work small on a long day, everything before the last
/// finished lift is settled for good; [segmentTrack] uses the same rules but
/// judges the whole track at the end, and the tests check that both agree.
class LiveSegmenter {
  // ignore: prefer_initializing_formals, the setter owns the public name
  LiveSegmenter({SkiMap? map}) : _map = map, _isLive = true;

  LiveSegmenter._offline(this._map) : _isLive = false;

  final bool _isLive;

  SkiMap? _map;
  final _points = <TrackPoint>[];
  final _nodes = <_Node>[];
  final _elevation = ElevationFuser();
  late final _filter = PointFilter(_onPoint);

  // Decoder: costs after the last final step, and where each state came from.
  final _steps = <_Step>[];
  var _costs = Float64List(_kinds);
  final _cameFrom = <int>[];

  // Everything before this step is settled and never looked at again.
  var _anchor = 0;
  final _settled = <Segment>[];

  List<Segment>? _segments;
  Map<(SegmentKind, int, int), Segment> _measured = {};
  var _activity = ActivityKind.unknown;

  /// Nobody sees the [activity] of these points.
  var _isCatchingUp = false;

  /// Sets or replaces the map; names of all segments are looked up again.
  set map(SkiMap? map) {
    if (identical(map, _map)) return;
    _map = map;
    _measured = {};
    _segments = null;
    for (var i = 0; i < _settled.length; i++) {
      final s = _settled[i];
      _settled[i] = _measure(s.kind, s.startIndex, s.endIndex);
    }
  }

  /// Takes the next recorded point. Constant work, however long the day.
  void add(TrackPoint p) {
    _points.add(p);
    _segments = null;
    _filter.add(_points.length - 1, p);
  }

  /// Takes the points of a day that goes on. Quicker than one by one, with the same result.
  void addAll(List<TrackPoint> points) {
    final newest = points.length - 10;
    for (var i = 0; i < points.length; i++) {
      _isCatchingUp = i < newest;
      add(points[i]);
    }
  }

  /// All segments so far; the last one is still going on and the end of the
  /// list may be judged differently once more points are known.
  List<Segment> get segments => _segments ??= List.unmodifiable(_buildSegments());

  Segment? get current => segments.isEmpty ? null : segments.last;

  /// What the person is doing now. [ActivityKind.unknown] at the very start and
  /// in a car, bus or plane.
  ActivityKind get activity => _activity;

  // ---- Nodes and steps ----------------------------------------------------

  void _onPoint(int index, TrackPoint p) {
    final t = secondsOf(p.time);
    final ele = _elevation.add(p);
    if (_nodes.isNotEmpty && t < _nodes.last.start + _nodeSeconds) {
      _nodes.last.add(index, t, p, ele);
      return;
    }
    _nodes.add(_Node(index, t, p, ele));
    if (_nodes.length < 3) return;
    _finishSteps();
    if (!_isLive) return;
    _updateActivity();
    if (_steps.length % 64 == 0) _settle();
  }

  /// Decides all steps whose surroundings are complete.
  void _finishSteps() {
    // The newest node may still take in points.
    final last = _nodes.length - 2;
    while (_steps.length < last) {
      final k = _steps.length;
      if (!_isSurrounded(k, last)) return;
      final step = _Step.at(_nodes, k, last);
      _steps.add(step);
      final next = Float64List(_kinds);
      _cameFrom.add(_advance(_costs, step, next));
      _costs = next;
    }
  }

  /// Whether the step from node [k] sees everything it will ever look at.
  bool _isSurrounded(int k, int last) {
    final until = _nodes[k + 1].t + _windowSeconds;
    for (var i = k + 1; i < last; i++) {
      if (_nodes[i + 1].t > until || _nodes[i + 1].t - _nodes[i].t > _gapSeconds) {
        return true;
      }
    }
    return false;
  }

  /// One decoder step from [from] to [to]; returns the packed origins.
  static int _advance(Float64List from, _Step step, Float64List to) {
    var packed = 0;
    var lowest = double.infinity;
    for (var s = 0; s < _kinds; s++) {
      var best = from[s];
      var origin = s;
      for (var o = 0; o < _kinds; o++) {
        if (o == s) continue;
        final ride = s == _Kind.ride.index || o == _Kind.ride.index;
        final cost = from[o] + (ride ? _rideChangeCost : _changeCost);
        if (cost < best) {
          best = cost;
          origin = o;
        }
      }
      to[s] = best + step.cost[s] * step.weight;
      packed |= origin << (2 * s);
      if (to[s] < lowest) lowest = to[s];
    }
    for (var s = 0; s < _kinds; s++) {
      to[s] -= lowest;
    }
    return packed;
  }

  static int _cheapest(Float64List costs) {
    var best = 0;
    for (var s = 1; s < _kinds; s++) {
      if (costs[s] < costs[best]) best = s;
    }
    return best;
  }

  /// Kind of every step from the anchor on, provisional ones included.
  Uint8List _decode() {
    final last = _nodes.length - 1;
    final origins = <int>[];
    var costs = _costs;
    for (var k = _steps.length; k < last; k++) {
      final step = _Step.at(_nodes, k, last);
      final next = Float64List(_kinds);
      origins.add(_advance(costs, step, next));
      costs = next;
    }
    final kinds = Uint8List(last - _anchor);
    var s = _cheapest(costs);
    for (var i = kinds.length - 1; i >= 0; i--) {
      kinds[i] = s;
      final k = _anchor + i;
      final packed = k < _steps.length ? _cameFrom[k] : origins[k - _steps.length];
      s = packed >> (2 * s) & 3;
    }
    return kinds;
  }

  // ---- Live activity ------------------------------------------------------

  void _updateActivity() {
    // Only the last minutes matter here, so the work stays constant.
    final last = _nodes.length - 1;
    var costs = _costs;
    _Step? step;
    for (var k = _steps.length; k < last; k++) {
      step = _Step.at(_nodes, k, last);
      final next = Float64List(_kinds);
      _advance(costs, step, next);
      costs = next;
    }
    step ??= _steps.last;
    final now = _nodes.last.t;
    final kind = _hasStopped() ? _Kind.still : _Kind.values[_cheapest(costs)];
    if (now - _nodes.first.t < 15) return;
    _activity = switch (kind) {
      _Kind.lift => ActivityKind.lift,
      _Kind.still => ActivityKind.rest,
      _Kind.ride => ActivityKind.unknown,
      _Kind.ski when !_isCatchingUp && _isRidingDown() => ActivityKind.lift,
      // Walking is no run, but slowing down does not end one either.
      _Kind.ski when _activity == ActivityKind.run || step.speed > 2 => ActivityKind.run,
      _Kind.ski => _activity == ActivityKind.lift ? ActivityKind.lift : ActivityKind.rest,
    };
  }

  /// Standing for 15 s is clear by itself; the decoder would need longer because
  /// it still averages over the movement before.
  bool _hasStopped() {
    final last = _nodes.length - 1;
    for (var i = last; i >= 0; i--) {
      if (_direct(i, last) > 8) return false;
      if (_nodes[last].t - _nodes[i].t >= 15) return true;
    }
    return false;
  }

  /// Whether the newest part of the track is a ride down on a known lift.
  bool _isRidingDown() {
    final last = _nodes.length - 1;
    return _ridesDown(math.max(0, last - 600), last, near: last).any((ride) => _isGoingOn(ride.to));
  }

  // ---- Blocks and segments ------------------------------------------------

  List<Segment> _buildSegments() {
    if (_points.isEmpty) return const [];
    if (_nodes.length < 2) {
      return _points.length < 2 ? const [] : [_measure(SegmentKind.rest, 0, _points.length - 1)];
    }
    final spans = _spans(_blocks());
    final used = <(SegmentKind, int, int), Segment>{};
    final out = [..._settled];
    for (var i = 0; i < spans.length; i++) {
      final s = spans[i];
      final from = s.from == 0 ? 0 : _nodes[s.from].index;
      final to = i == spans.length - 1 ? _points.length - 1 : _nodes[s.to].index;
      final key = (s.kind, from, to);
      out.add(used[key] = _measured[key] ?? _measure(s.kind, from, to));
    }
    _measured = used;
    return out;
  }

  Segment _measure(SegmentKind kind, int from, int to) {
    final map = _map;
    final segment = measureSegment(_points, kind, from, to, heights: map?.heights ?? Heights.none);
    if (map == null || map.isEmpty || kind == SegmentKind.rest) return segment;
    final part = _points.sublist(from, to + 1);
    if (kind == SegmentKind.lift) {
      final lift = matchLift(part, map);
      return lift == null
          ? segment
          : segment.copyWith(
              featureId: lift.id,
              featureName: lift.name ?? lift.ref,
              featureIds: [lift.id],
            );
    }
    final pistes = matchPistes(part, map);
    if (pistes.isEmpty) return segment;
    final main = pistes.reduce((a, b) => lineLengthM(b.line) > lineLengthM(a.line) ? b : a);
    return segment.copyWith(
      featureId: main.id,
      featureName: main.name ?? main.ref,
      featureIds: [for (final p in pistes) p.id],
    );
  }

  /// Moves the anchor to the last lift once nothing before it can change.
  void _settle() {
    final blocks = _blocks();
    final lift = blocks.lastIndexWhere((b) => b.kind == _Kind.lift);
    if (lift <= 0) return;
    final block = blocks[lift];
    // The lift must be over for good: no more merging with what follows.
    if (_nodes.last.t - _nodes[block.to].t < _stoppedLiftSeconds + 60) return;
    if (_agreedUntil() < block.to) return;
    // The lift itself takes part, since it shapes what comes right before it.
    final before = _spans(blocks.sublist(0, lift + 1))..removeLast();
    for (final s in before) {
      final from = s.from == 0 ? 0 : _nodes[s.from].index;
      _settled.add(_measure(s.kind, from, _nodes[s.to].index));
    }
    _anchor = block.from;
  }

  /// The step up to which all possible continuations share the same past.
  int _agreedUntil() {
    var states = {0, 1, 2, 3};
    for (var k = _steps.length - 1; k >= _anchor; k--) {
      states = {for (final s in states) _cameFrom[k] >> (2 * s) & 3};
      if (states.length == 1) return k;
    }
    return _anchor;
  }

  /// Blocks of equal kind after judging each as a whole.
  List<_Block> _blocks() {
    final kinds = _decode();
    var blocks = <_Block>[];
    for (var i = 0; i < kinds.length; i++) {
      final kind = _Kind.values[kinds[i]];
      final k = _anchor + i;
      if (blocks.isNotEmpty && blocks.last.kind == kind) {
        blocks.last.to = k + 1;
      } else {
        blocks.add(_Block(kind, k, k + 1));
      }
    }
    blocks = [
      for (final b in _joinLifts(blocks)) ...b.kind == _Kind.lift ? _splitTransfers(b) : [b],
    ];
    for (final b in blocks) {
      if (b.kind == _Kind.lift) b.kind = _judgeLift(b);
    }
    blocks = _cutOutRidesDown(_mergeEqual(blocks));
    blocks = [
      for (final b in blocks) ...b.kind == _Kind.ski ? _splitCableRide(b) : [b],
    ];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (b.kind != _Kind.ski) continue;
      if (_isOnFoot(b)) {
        b.kind = _Kind.still;
      } else if (_isPartOfDrive(blocks, i)) {
        b.kind = _Kind.ride;
      }
    }
    return _joinStops(_mergeEqual(blocks));
  }

  /// Under a roof the position wanders off and comes back, which looks like
  /// movement and cuts one long stop into several short ones.
  List<_Block> _joinStops(List<_Block> blocks) {
    final out = <_Block>[];
    for (final b in blocks) {
      if (b.kind == _Kind.still &&
          out.length >= 2 &&
          out[out.length - 2].kind == _Kind.still &&
          out.last.kind == _Kind.ski &&
          _isWandering(out.last)) {
        out.removeLast();
        out.last.to = b.to;
      } else {
        out.add(b);
      }
    }
    return out;
  }

  /// Whether [b] ends where it began and never got far, which nobody manages
  /// by skiing down. Movement with good fixes all along is believed.
  bool _isWandering(_Block b) {
    final net = _direct(b.from, b.to);
    if (net > _sameSpotM || _pathOf(b) < 2 * net) return false;
    var isSure = true;
    for (var k = b.from; k <= b.to; k++) {
      if (_direct(b.from, k) > _wanderingM) return false;
      isSure = isSure && _nodes[k].isSure;
    }
    return !isSure;
  }

  static List<_Block> _mergeEqual(List<_Block> blocks) {
    final out = <_Block>[];
    for (final b in blocks) {
      if (out.isNotEmpty && out.last.kind == b.kind && b.kind != _Kind.lift) {
        out.last.to = b.to;
      } else {
        out.add(b);
      }
    }
    return out;
  }

  _Step _stepAt(int k) => k < _steps.length ? _steps[k] : _Step.at(_nodes, k, _nodes.length - 1);

  double _seconds(_Block b) => _nodes[b.to].t - _nodes[b.from].t;

  double _direct(int a, int b) => flatM(_nodes[a].lat, _nodes[a].lon, _nodes[b].lat, _nodes[b].lon);

  /// A stopped lift and a flat stretch between two pylons do not end the ride.
  /// Getting off and walking to the next lift does.
  List<_Block> _joinLifts(List<_Block> blocks) {
    final out = <_Block>[];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      out.add(b);
      if (b.kind != _Kind.lift || out.length < 3) continue;
      var a = out.length - 2;
      while (a > 0 && out[a].kind != _Kind.lift) {
        a--;
      }
      if (out[a].kind != _Kind.lift || !_sameRide(out[a], b)) continue;
      // A flat stretch of a fast cable car looks like a vehicle.
      final hasRide = out.skip(a + 1).any((m) => m.kind == _Kind.ride);
      if (hasRide && !_isStraight(out[a].from, b.to, 0.02)) continue;
      out[a].to = b.to;
      out.length = a + 1;
    }
    return out;
  }

  bool _sameRide(_Block a, _Block b) {
    final seconds = _nodes[b.from].t - _nodes[a.to].t;
    if (seconds > _stoppedLiftSeconds) return false;
    final moved = _direct(a.to, b.from);
    final turn = _angleBetween(_heading(a.from, a.to), _heading(b.from, b.to));
    if (turn > 20) return false;
    if (moved < 35) return true;
    // Creeping through a station: nobody changes lifts that fast and that straight.
    if (moved < 100 && seconds < 60 && _isStraight(a.from, b.to, 0.012)) return true;
    // Still gliding on along the same line, which may bend a little, at about
    // the lift's own speed.
    final ahead = _heading(a.to, b.from);
    if (_angleBetween(_heading(a.from, a.to), ahead) >= 15 &&
        _angleBetween(ahead, _heading(b.from, b.to)) >= 15) {
      return false;
    }
    final usual = _medianSpeed(a);
    var gliding = 0.0, path = 0.0;
    for (var k = a.to; k < b.from; k++) {
      final step = _direct(k, k + 1), speed = _stepAt(k).speed;
      path += step;
      if (speed > usual * 0.6 && speed < usual * 1.6) gliding += step;
    }
    return gliding > path * 0.7 && _isStraight(a.to, b.from, 0.03);
  }

  /// Finds walks between two lifts, or to a lift, that were too short to stand
  /// out by themselves: a stretch at walking pace that is flat while the rest climbs.
  /// A lift that merely runs slowly keeps climbing.
  List<_Block> _splitTransfers(_Block b) {
    final slow = math.min(2.0, _medianSpeed(b) * 0.65);
    final grade = (_eleAt(b.to) - _eleAt(b.from)) / _pathOf(b);
    final out = <_Block>[];
    var from = b.from, start = -1;
    for (var k = b.from; k <= b.to; k++) {
      final i = math.max(b.from, k - 1), j = math.min(b.to, k + 2);
      final isSlow = k < b.to && _direct(i, j) / (_nodes[j].t - _nodes[i].t) < slow;
      if (isSlow) {
        if (start < 0) start = k;
        continue;
      }
      if (start < 0) continue;
      final seconds = _nodes[k].t - _nodes[start].t, moved = _direct(start, k);
      final climbed = _eleAt(k) - _eleAt(start);
      final walked = seconds >= 16 && moved >= 20 && moved / seconds > 0.6;
      // Elevation is uncertain by a few metres over such a short stretch.
      final flat = climbed < grade * moved * 0.4 + 2;
      final turns =
          start > b.from &&
          k < b.to &&
          _angleBetween(_heading(b.from, start), _heading(k, b.to)) > 25;
      if (walked && (flat || turns)) {
        if (start > from) out.add(_Block(_Kind.lift, from, start));
        out.add(_Block(_Kind.ski, start, k));
        from = k;
      }
      start = -1;
    }
    return [...out, if (from < b.to) _Block(_Kind.lift, from, b.to)];
  }

  double _heading(int a, int b) {
    final p = _nodes[a], q = _nodes[b];
    return math.atan2((q.lon - p.lon) * math.cos(p.lat * math.pi / 180), q.lat - p.lat) *
        180 /
        math.pi;
  }

  static double _angleBetween(double a, double b) {
    final d = (a - b).abs() % 360;
    return d > 180 ? 360 - d : d;
  }

  /// Lift, or something else that went uphill?
  _Kind _judgeLift(_Block b) {
    final seconds = _seconds(b);
    final gain = _eleAt(b.to) - _eleAt(b.from);
    // Momentum over a hump, or a short climb on skis.
    if (gain < _minLiftGainM || seconds < _minLiftSeconds) return _Kind.ski;
    if (gain < 2 * _minLiftGainM && !_isSteady(b, 0.2)) return _Kind.ski;
    final net = _direct(b.from, b.to);
    var path = 0.0;
    var from = b.from;
    for (var i = b.from + 1; i <= b.to; i++) {
      // Chords of 15 s and more, so that jitter does not look like curves.
      if (i < b.to && _nodes[i].t - _nodes[from].t < 15) continue;
      path += _direct(from, i);
      from = i;
    }
    final straight = path <= 0 ? 0.0 : net / path;
    final speed = _medianSpeed(b);
    // On foot, on touring skis or in a vehicle on a winding road.
    final isLift = (speed >= 1.4 || gain / seconds > 1) && straight >= (speed > 7 ? 0.9 : 0.7);
    return isLift ? _Kind.lift : _Kind.ride;
  }

  /// Smoothed over the neighbouring nodes; NaN when unknown.
  double _eleAt(int i) {
    var sum = 0.0, n = 0;
    for (var j = math.max(0, i - 1); j <= math.min(_nodes.length - 1, i + 1); j++) {
      final e = _nodes[j].ele;
      if (e.isNaN || (_nodes[j].t - _nodes[i].t).abs() > 10) continue;
      sum += e;
      n++;
    }
    return n == 0 ? _nodes[i].ele : sum / n;
  }

  /// A gondola down looks like an easy run, but follows the cable at the pace of the lift.
  List<_Block> _cutOutRidesDown(List<_Block> blocks) {
    if (_map?.lifts.isEmpty ?? true) return blocks;
    final out = <_Block>[];
    for (var i = 0; i < blocks.length;) {
      if (blocks[i].kind == _Kind.lift) {
        out.add(blocks[i++]);
        continue;
      }
      var end = i;
      while (end < blocks.length && blocks[end].kind != _Kind.lift) {
        end++;
      }
      final rides = _ridesDown(blocks[i].from, blocks[end - 1].to);
      for (final b in blocks.getRange(i, end)) {
        var from = b.from;
        for (final ride in rides) {
          if (ride.to <= from || ride.from >= b.to) continue;
          if (ride.from > from) out.add(_Block(b.kind, from, ride.from));
          if (ride.from >= b.from) out.add(ride);
          from = math.min(ride.to, b.to);
        }
        if (from < b.to) out.add(_Block(b.kind, from, b.to));
      }
      i = end;
    }
    return out;
  }

  /// The rides down between two nodes, in order. Only on lifts close to the node [near],
  /// if given.
  List<_Block> _ridesDown(int from, int to, {int? near}) {
    final map = _map;
    if (map == null) return const [];
    final index = MapIndex.of(map).lifts;
    final lifts = {
      for (var k = near ?? from; k <= to; k += 5) ...index.near(_geoAt(k), _besideCableM),
    };
    final found = [
      for (final i in lifts)
        if (map.lifts[i].type.carriesDown) ..._ridesDownOn(map.lifts[i], from, to),
    ]..sort((a, b) => (b.to - b.from).compareTo(a.to - a.from));
    final rides = <_Block>[];
    for (final ride in found) {
      if (rides.every((r) => ride.to <= r.from || ride.from >= r.to)) rides.add(ride);
    }
    return rides..sort((a, b) => a.from.compareTo(b.from));
  }

  GeoPoint _geoAt(int k) => GeoPoint(_nodes[k].lat, _nodes[k].lon);

  bool _isGoingOn(int node) => node >= _nodes.length - 3;

  List<_Block> _ridesDownOn(Lift lift, int from, int to) {
    final length = lineLengthM(lift.line);
    final out = <_Block>[];
    final at = <({double alongM, double distanceM})>[];
    // The stretch looked at: highest node so far, and the lowest after it.
    int? top;
    var low = from;
    void finish() {
      if (top == null) return;
      final ride = _rideWithin(top!, low, lift, length, (k) => at[k - from]);
      if (ride != null) out.add(ride);
      top = null;
    }

    for (var k = from; k <= to; k++) {
      final place = projectOnLine(_geoAt(k), lift.line);
      if (place == null) return const [];
      at.add((alongM: place.alongM, distanceM: place.distanceM));
      final isNear = place.distanceM < 2 * _besideCableM;
      if (top != null && (!isNear || place.alongM > at[low - from].alongM + _besideCableM)) {
        finish();
      }
      if (!isNear) continue;
      if (top == null || place.alongM >= at[top! - from].alongM) {
        top = low = k;
      } else if (place.alongM <= at[low - from].alongM) {
        low = k;
      }
    }
    finish();
    return out;
  }

  /// The ride down on [lift] from node [from] to [to] without the time in the stations,
  /// or null if it is skiing: that swings out, changes its speed all the time and hardly
  /// ever follows a cable from the top to the bottom.
  _Block? _rideWithin(
    int from,
    int to,
    Lift lift,
    double length,
    ({double alongM, double distanceM}) Function(int node) at,
  ) {
    // It may have stood still on the way.
    List<double> speeds() => [
      for (var k = from; k < to; k++)
        if (_stepAt(k).speed > 1) _stepAt(k).speed,
    ];
    final usual = medianOf(speeds());
    if (usual == null) return null;
    while (from < to && _stepAt(from).speed < usual * 0.6) {
      from++;
    }
    while (to > from && _stepAt(to - 1).speed < usual * 0.6) {
      to--;
    }
    final down = at(from).alongM - at(to).alongM;
    final most = length * 0.6;
    if (down < (_isGoingOn(to) ? math.min(most, 300) : most) || down < 100) return null;
    if (at(from).alongM < length - math.max(100, length * 0.1)) return null;

    final v = speeds()..sort();
    final middle = v[v.length ~/ 2];
    final low = v[v.length ~/ 10], high = v[v.length * 9 ~/ 10];
    if (middle < 1.5 || middle > typicalLiftSpeed(lift, length) * 1.6) return null;
    if (high - low > middle * 0.4) return null;

    var path = 0.0;
    var beside = 0;
    for (var k = from; k < to; k++) {
      if (_stepAt(k).speed > 1) path += _direct(k, k + 1);
      if (at(k).distanceM > _besideCableM) beside++;
    }
    if (path > down * 1.08 || beside > (to - from) * 0.1) return null;
    return _Block(_Kind.lift, from, to);
  }

  /// Without a map, riding down in a gondola: a dead straight line at constant speed, which
  /// nobody skis for minutes. Also finds lifts in tracks without elevation.
  List<_Block> _splitCableRide(_Block b) {
    if (_seconds(b) < 100 || b.to - b.from < 12) return [b];
    // Leave out walking in and out of the stations.
    final slow = _medianSpeed(b) * 0.6;
    var from = b.from, to = b.to;
    while (from < to && _stepAt(from).speed < slow) {
      from++;
    }
    while (to > from && _stepAt(to - 1).speed < slow) {
      to--;
    }
    final ride = _Block(_Kind.lift, from, to);
    if (to - from < 12 || !_isSteady(ride, 0.12) || !_isStraightLine(ride)) {
      return [b];
    }
    return [
      if (from > b.from) _Block(_Kind.ski, b.from, from),
      ride,
      if (to < b.to) _Block(_Kind.ski, to, b.to),
    ];
  }

  bool _isStraightLine(_Block b) =>
      _direct(b.from, b.to) >= 400 && _isStraight(b.from, b.to, 0.012);

  /// Whether nearly all nodes are within [spread] of the length from the line.
  bool _isStraight(int from, int to, double spread) {
    final net = _direct(from, to);
    if (net == 0) return false;
    final p = _nodes[from], q = _nodes[to];
    final cosLat = math.cos(p.lat * math.pi / 180);
    final dx = (q.lon - p.lon) * cosLat, dy = q.lat - p.lat;
    final squared = dx * dx + dy * dy;
    final allowed = math.max(12.0, net * spread);
    var off = 0;
    for (var i = from + 1; i < to; i++) {
      final x = (_nodes[i].lon - p.lon) * cosLat, y = _nodes[i].lat - p.lat;
      if ((x * dy - y * dx).abs() / squared * net > allowed) off++;
    }
    return off <= (to - from) * 0.05;
  }

  double _medianSpeed(_Block b) =>
      medianOf([for (var k = b.from; k < b.to; k++) _stepAt(k).speed])!;

  /// Constant speed apart from both ends, as on any lift that does not stop.
  bool _isSteady(_Block b, double spread) {
    final trim = (b.to - b.from) ~/ 8;
    final v = [for (var k = b.from + trim; k < b.to - trim; k++) _stepAt(k).speed]..sort();
    if (v.isEmpty) return false;
    final middle = v[v.length ~/ 2];
    final low = v[v.length ~/ 10], high = v[v.length * 9 ~/ 10];
    return middle > 1.5 && middle < 12 && high - low < middle * spread * 2.5;
  }

  /// A downhill road looks like an easy piste, but nobody skis straight into a
  /// long drive without stopping to take off the skis.
  bool _isPartOfDrive(List<_Block> blocks, int i) {
    final b = blocks[i];
    final nextToDrive = [
      if (i > 0) blocks[i - 1],
      if (i + 1 < blocks.length) blocks[i + 1],
    ].any((n) => n.kind == _Kind.ride && _pathOf(n) > 1500);
    if (!nextToDrive) return false;
    final drop = _eleAt(b.from) - _eleAt(b.to);
    return drop.isNaN || drop < _pathOf(b) * 0.08;
  }

  double _pathOf(_Block b) {
    var path = 0.0;
    for (var k = b.from; k < b.to; k++) {
      path += _direct(k, k + 1);
    }
    return path;
  }

  /// Shuffling in a queue, walking to the hut or the bus.
  bool _isOnFoot(_Block b) {
    for (var k = b.from; k < b.to; k++) {
      if (_stepAt(k).speed > 2) return false;
    }
    final path = _pathOf(b);
    if (path < 120 && _direct(b.from, b.to) < 80) return true;
    return (_eleAt(b.from) - _eleAt(b.to)).abs() < path * 0.05;
  }

  /// Turns blocks into the final sequence: between lifts, long stops and
  /// vehicles there is one run at most, everything left over is rest.
  List<_Span> _spans(List<_Block> blocks) {
    final spans = <_Span>[];
    void put(SegmentKind kind, int from, int to) {
      if (from >= to) return;
      final last = spans.isEmpty ? null : spans.last;
      if (kind == SegmentKind.rest && last?.kind == kind) {
        last!.to = to;
      } else {
        spans.add(_Span(kind, from, to));
      }
    }

    for (var i = 0; i < blocks.length;) {
      final b = blocks[i];
      if (b.kind == _Kind.lift) {
        put(SegmentKind.lift, b.from, b.to);
        i++;
        continue;
      }
      if (b.kind == _Kind.ride || _isLongStop(b)) {
        put(SegmentKind.rest, b.from, b.to);
        i++;
        continue;
      }
      var end = i;
      while (end < blocks.length &&
          (blocks[end].kind == _Kind.ski || blocks[end].kind == _Kind.still) &&
          !_isLongStop(blocks[end])) {
        end++;
      }
      final skis = [
        for (final g in blocks.getRange(i, end))
          if (g.kind == _Kind.ski) g,
      ];
      final from = b.from, to = blocks[end - 1].to;
      if (skis.isNotEmpty && _isRun(skis)) {
        put(SegmentKind.rest, from, skis.first.from);
        put(SegmentKind.run, skis.first.from, skis.last.to);
        put(SegmentKind.rest, skis.last.to, to);
      } else {
        put(SegmentKind.rest, from, to);
      }
      i = end;
    }
    return _absorbShortRests(spans);
  }

  bool _isLongStop(_Block b) => b.kind == _Kind.still && _seconds(b) >= _longStopSeconds;

  /// Between the first and last known elevation, NaN without any.
  double _dropOf(_Block b) {
    var from = b.from, to = b.to;
    while (from < to && _nodes[from].ele.isNaN) {
      from++;
    }
    while (to > from && _nodes[to].ele.isNaN) {
      to--;
    }
    return _eleAt(from) - _eleAt(to);
  }

  /// Skiing goes down, and faster than walking.
  bool _isRun(List<_Block> skis) {
    var drop = 0.0, path = 0.0, fastest = 0.0;
    var known = false;
    for (final b in skis) {
      final d = _dropOf(b);
      if (!d.isNaN) {
        drop += d;
        known = true;
      }
      for (var k = b.from; k < b.to; k++) {
        path += _direct(k, k + 1);
        fastest = math.max(fastest, _stepAt(k).speed);
      }
    }
    if (!known) return path > 300 && fastest > 4;
    // No slope is steeper than 45° for a whole run: that is a wandering
    // elevation while somebody strolls through town.
    final away = _direct(skis.first.from, skis.last.to);
    return drop >= _minRunDropM && drop <= away && fastest > 2.2;
  }

  /// The few seconds between getting off a lift and skiing away are no break.
  List<_Span> _absorbShortRests(List<_Span> spans) {
    final out = <_Span>[];
    for (var i = 0; i < spans.length; i++) {
      final s = spans[i];
      final next = i + 1 < spans.length ? spans[i + 1] : null;
      final short = s.kind == SegmentKind.rest && _nodes[s.to].t - _nodes[s.from].t < 20;
      if (short && next?.kind == SegmentKind.run) {
        next!.from = s.from;
      } else if (short && next != null && out.isNotEmpty && out.last.kind == SegmentKind.run) {
        out.last.to = s.to;
      } else {
        out.add(s);
      }
    }
    return out;
  }
}

const _nodeSeconds = 3.5;

/// Speeds are taken over this much time on either side of a step.
const _windowSeconds = 12.0;

/// Longer pauses between points are not averaged over.
const _gapSeconds = 20.0;

/// Price of changing the kind of movement, in seconds of clear evidence.
const _changeCost = 12.0;
const _rideChangeCost = 30.0;

const _minLiftGainM = 20.0;
const _minLiftSeconds = 50.0;
const _stoppedLiftSeconds = 240.0;
const _minRunDropM = 15.0;
const _longStopSeconds = 300.0;

/// How far apart both ends of an apparent movement may be to count as the same
/// place, and how far it may have led away in between.
const _sameSpotM = 40.0;
const _wanderingM = 100.0;

/// How far from the cable the GPS may see someone who hangs on it.
const _besideCableM = 35.0;

/// Kinds of movement; at most four, since origins are packed into two bits.
enum _Kind {
  lift,
  ski,
  still,

  /// Car, bus, train or plane; also climbing on foot.
  ride,
}

const _kinds = 4;

class _Block {
  _Block(this.kind, this.from, this.to);

  _Kind kind;

  /// First and last node.
  final int from;
  int to;
}

class _Span {
  _Span(this.kind, this.from, this.to);

  final SegmentKind kind;
  int from, to;
}

/// Mean of the points within a few seconds.
class _Node {
  _Node(this.index, this.start, TrackPoint p, double? ele) {
    add(index, start, p, ele);
  }

  /// First point of the node in the original list.
  final int index;
  final double start;
  var _n = 0, _eleN = 0;
  var t = 0.0, lat = 0.0, lon = 0.0, ele = double.nan;

  /// Whether every fix is known to be good.
  var isSure = true;

  void add(int index, double time, TrackPoint p, double? e) {
    _n++;
    t += (time - t) / _n;
    lat += (p.lat - lat) / _n;
    lon += (p.lon - lon) / _n;
    isSure = isSure && p.accuracy != null && !isPoorFix(p);
    if (e == null) return;
    _eleN++;
    ele = _eleN == 1 ? e : ele + (e - ele) / _eleN;
  }
}

/// Movement between two neighbouring nodes and what it costs per second to call
/// it lift, ski, still or ride.
class _Step {
  _Step._(this.speed, this.weight, this.cost);

  /// Horizontal, m/s.
  final double speed;
  final double weight;
  final Float64List cost;

  /// Looks at the nodes up to [last] around the step from node [k].
  static _Step at(List<_Node> nodes, int k, int last) {
    final p = nodes[k], q = nodes[k + 1];
    final dt = q.t - p.t;
    if (dt > _gapSeconds) {
      final moved = flatM(p.lat, p.lon, q.lat, q.lon);
      return _Step._(moved / dt, math.min(dt, 60), _costs(moved / dt, (q.ele - p.ele) / dt, dt));
    }
    var a = k, b = k + 1;
    while (a > 0 &&
        nodes[a - 1].t >= p.t - _windowSeconds &&
        nodes[a].t - nodes[a - 1].t <= _gapSeconds) {
      a--;
    }
    while (b < last &&
        nodes[b + 1].t <= q.t + _windowSeconds &&
        nodes[b + 1].t - nodes[b].t <= _gapSeconds) {
      b++;
    }
    var path = 0.0;
    var n = 0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
    for (var i = a; i <= b; i++) {
      if (i > a) {
        final before = nodes[i - 1];
        path += flatM(before.lat, before.lon, nodes[i].lat, nodes[i].lon);
      }
      final e = nodes[i].ele;
      if (e.isNaN) continue;
      final x = nodes[i].t - p.t;
      n++;
      sx += x;
      sy += e;
      sxx += x * x;
      sxy += x * e;
    }
    final seconds = nodes[b].t - nodes[a].t;
    // Tight turns cover little ground; jitter covers none but has some path.
    final net = flatM(nodes[a].lat, nodes[a].lon, nodes[b].lat, nodes[b].lon);
    final speed = math.max(net, path * 0.6) / seconds;
    final det = n * sxx - sx * sx;
    final climb = n < 2 || det <= 0 ? double.nan : (n * sxy - sx * sy) / det;
    return _Step._(speed, dt, _costs(speed, climb, dt));
  }

  static double _ramp(double v, double from, double to) =>
      ((v - from) / (to - from)).clamp(0.0, 1.0);

  static Float64List _costs(double speed, double climb, double dt) {
    final known = !climb.isNaN;
    final vs = known ? climb : 0.0;
    double lift, ski, still, ride;
    // The faster, the surer: a few seconds of real skiing between two stops count.
    still = _ramp(speed, 0.5, 1.5) + 1.5 * _ramp(speed, 4, 8);
    if (dt > 120 && vs * dt > 40 && vs > 0.1) {
      // Recording paused or GPS lost during the ride: only a lift gains that much.
      return Float64List.fromList([0, 1, 1, 0.7]);
    }
    if (dt >= _longStopSeconds && (-vs * dt < 40 || -vs < 0.08 * speed)) {
      // Nobody knows what happened, and it was not simply skiing down.
      return Float64List.fromList([1, 1, 0, 0]);
    }
    if (speed > 36) {
      lift = ski = still = 1;
      ride = 0;
    } else if (speed > 8 && vs > -0.02 * speed && known) {
      // Fast without going down: no skier does that for long. Fast lifts are steep.
      ski = 1;
      lift = vs > 0.12 * speed ? 0 : 0.9;
      ride = lift == 0 ? 0.5 : 0;
    } else if (speed < 0.6) {
      lift = 0.7;
      ski = 0.7;
      ride = 0.35;
    } else {
      final up = known ? _ramp(vs, -0.05, 0.25) : 0.2;
      final slow = 0.4 * (1 - _ramp(speed, 0.6, 1.5));
      lift = math.max(1 - up, slow);
      ski = math.max(up, slow);
      ride = speed > 1.5 ? 0.5 : 0.35;
    }
    return Float64List.fromList([lift, ski, still, ride]);
  }
}
