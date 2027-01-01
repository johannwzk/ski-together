import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// Moves the marker of one person without jumps, while what is known about them comes in
/// pieces. Small mistakes are made good on the way, along the lift or piste; after a large
/// one the marker goes out at the old place and comes up at the new one.
class PersonMotion {
  /// Beyond this nobody is moved across the map any more.
  static const _farM = 150.0;

  /// A lift never runs backwards: whoever was shown this much too far up rides on more
  /// slowly until it is true.
  static const _aheadM = 60.0;
  static const _slower = 0.6;

  /// More than anybody goes from one picture to the next.
  static const _jumpM = 30.0;

  /// Beyond this a place is not on the way.
  static const _offWayM = 20.0;

  /// Most of a mistake is gone after this many seconds, all of it after about a second.
  static const _settleS = 0.3;
  static const _fadeS = 0.6;

  _Way? _way;
  bool _onLift = false;
  GeoPoint? _target;

  /// Metres along the way by which the marker is behind (or, below zero, ahead).
  double _behindM = 0;

  /// What is left of a move that follows no line.
  var _offLat = 0.0, _offLon = 0.0;

  /// From 0 to 1 while the marker comes up at another place than before.
  double _shown = 1;
  GeoPoint? _before;

  /// Metres still to go to the end of the way, as far as is known.
  double _leftM = 0;

  /// Metres per second along the way.
  double get speed => _speed;
  double _speed = 0;

  /// Where the marker belongs now; only after [toward].
  GeoPoint get at {
    final on = _way?.at(_leftM + _behindM) ?? _target!;
    return _offLat == 0 && _offLon == 0 ? on : GeoPoint(on.lat + _offLat, on.lon + _offLon);
  }

  double get opacity => _shown;

  /// Where the marker goes out meanwhile.
  GeoPoint? get before => _before;

  /// How fast the marker itself goes, in metres per second. Zero once it is where it belongs
  /// and stays there.
  double get pace {
    if (_before != null) return double.infinity;
    if (_behindM < 0 && !_returns) return _speed * (1 - _slower);
    final off = _offLat == 0 && _offLon == 0 ? 0.0 : distanceM(at, _way?.at(_leftM) ?? _target!);
    return _speed + (_behindM.abs() + off) / _settleS;
  }

  /// Whoever stands on a piste is where they are; a lift is waited for.
  bool get _returns => _speed == 0 && !_onLift;

  /// The line they came along since the last news, as far as the marker.
  List<GeoPoint> get behind => _way?.until(_leftM + _behindM) ?? const [];

  /// They are at [point] now. On a [way], the line from their last known place on, [ahead] is
  /// what remains of it. Without [smoothly] the marker is there at once.
  void toward(
    GeoPoint point, {
    List<GeoPoint> way = const [],
    List<GeoPoint> ahead = const [],
    double speed = 0,
    bool onLift = false,
    bool smoothly = true,
  }) {
    final was = _target == null ? null : at;
    final leftBefore = _leftM;
    final before = _leftM + _behindM;
    final known = _way;
    final left = lineLengthM(ahead);
    var next = way.length < 2
        ? null
        : identical(way, known?.points)
        ? known
        : _Way(way);
    // Nothing can be said about them any more, or they have left the way.
    if (next != null && distanceM(next.at(left), point) > _offWayM) next = null;
    final same = next != null && identical(next, known);
    _leftM = next == null ? 0 : math.min(left, next.lengthM);
    _way = next;
    _target = point;
    _speed = speed;
    _onLift = onLift;
    if (!smoothly || was == null) return _settle();
    if (same) {
      // The guess itself has changed, or the last look is long ago.
      final jump = leftBefore - _leftM;
      if (jump.abs() > _jumpM) _behindM += jump;
      return;
    }

    // Something new is known. Is the marker still on the way they are on?
    if (next != null && before <= next.lengthM && distanceM(next.at(before), was) < 25) {
      final behind = before - _leftM;
      if (behind <= _farM && behind >= -_aheadM) {
        _behindM = behind;
        _offLat = _offLon = 0;
        return;
      }
    }
    _behindM = 0;
    _offLat = _offLon = 0;
    final on = at;
    final metres = distanceM(was, on);
    if (metres > _farM) {
      _before = was;
      _shown = 0;
    } else if (metres > 1) {
      _offLat = was.lat - on.lat;
      _offLon = was.lon - on.lon;
    }
  }

  void pass(double seconds) {
    final rest = math.exp(-seconds / _settleS);
    if (_behindM > 0 || _returns) {
      _behindM *= rest;
      if (_behindM.abs() < 0.5) _behindM = 0;
    } else {
      _behindM = math.min(0, _behindM + _speed * _slower * seconds);
    }
    _offLat *= rest;
    _offLon *= rest;
    if (_offLat.abs() < 5e-6 && _offLon.abs() < 5e-6) _offLat = _offLon = 0;
    if (_before == null) return;
    _shown = math.min(1, _shown + seconds / _fadeS);
    if (_shown == 1) _before = null;
  }

  void _settle() {
    _behindM = _offLat = _offLon = 0;
    _shown = 1;
    _before = null;
  }
}

/// A line on which places go by the metres to its end.
class _Way {
  _Way(this.points) {
    for (var i = points.length - 2; i >= 0; i--) {
      _left[i] = _left[i + 1] + distanceM(points[i], points[i + 1]);
    }
  }

  final List<GeoPoint> points;
  late final _left = List.filled(points.length, 0.0);
  double get lengthM => _left.first;

  /// The last corner before the place.
  int _corner(double leftM) {
    var from = 0, to = points.length - 1;
    while (to - from > 1) {
      final middle = (from + to) ~/ 2;
      if (_left[middle] >= leftM) {
        from = middle;
      } else {
        to = middle;
      }
    }
    return from;
  }

  GeoPoint at(double leftM) {
    final i = _corner(leftM);
    final a = points[i], b = points[i + 1], length = _left[i] - _left[i + 1];
    final t = length == 0 ? 1.0 : ((_left[i] - leftM) / length).clamp(0.0, 1.0);
    return GeoPoint(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t);
  }

  List<GeoPoint> until(double leftM) => [...points.take(_corner(leftM) + 1), at(leftM)];
}
