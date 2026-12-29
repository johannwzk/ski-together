import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../map/map_scene.dart';

/// Own track of the running session as lines for the map.
///
/// Fixes closer than a few metres are left out, and only the short tail changes
/// with every fix, so a full day does not slow the map down.
class LiveTrack extends ChangeNotifier {
  LiveTrack(this._recorder) {
    _recorder.live.addListener(_onLive);
    _onLive();
  }

  static const _minStepM = 8.0;
  static const _tailLength = 120;

  /// A hole this long means recording was paused: no line across it.
  static const _gap = Duration(minutes: 2);

  final RecorderController _recorder;
  String? _sessionId;
  bool _loading = false;
  Color _color = const Color(0xFF000000);
  List<List<GeoPoint>> _lines = [];
  DateTime? _lastTime;
  int _tailStart = 0;

  List<TrackLine> settled = const [];
  List<TrackLine> tail = const [];

  List<GeoPoint> get points => [for (final l in _lines) ...l];

  set color(Color value) {
    if (value == _color) return;
    _color = value;
    _settle();
  }

  void _onLive() {
    final live = _recorder.live.value;
    if (live.sessionId != _sessionId) {
      _sessionId = live.sessionId;
      _lines = [];
      _lastTime = null;
      _settle();
      notifyListeners();
      if (_sessionId != null) _load(_sessionId!);
      return;
    }
    final last = live.last;
    if (_loading || last == null || last.time == _lastTime) return;
    if (!_add(last)) return;
    if (_lines.last.length - _tailStart > _tailLength || _tailStart == 0) _settle();
    _updateTail();
    notifyListeners();
  }

  Future<void> _load(String id) async {
    _loading = true;
    final points = await _recorder.currentTrack();
    _loading = false;
    if (id != _sessionId) return;
    points.forEach(_add);
    _settle();
    notifyListeners();
  }

  bool _add(TrackPoint p) {
    final pause = _lastTime == null || p.time.difference(_lastTime!) > _gap;
    _lastTime = p.time;
    if (pause) {
      _lines.add([p.geo]);
      _tailStart = 0;
      return true;
    }
    if (distanceM(_lines.last.last, p.geo) < _minStepM) return false;
    _lines.last.add(p.geo);
    return true;
  }

  /// Moves everything into the part of the track that stays as it is.
  void _settle() {
    settled = [for (final l in _lines) TrackLine(List.of(l), _color)];
    _tailStart = _lines.isEmpty ? 0 : _lines.last.length - 1;
    _updateTail();
  }

  void _updateTail() =>
      tail = [if (_lines.isNotEmpty) TrackLine(_lines.last.sublist(_tailStart), _color)];

  @override
  void dispose() {
    _recorder.live.removeListener(_onLive);
    super.dispose();
  }
}
