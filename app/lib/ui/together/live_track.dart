import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../map/map_scene.dart';

/// The run being skied, or the one before the lift, as a thin line for the map.
/// Older runs would only hide the pistes; My day and History show them.
class LiveTrack extends ChangeNotifier {
  LiveTrack(this._recorder) {
    _recorder.live.addListener(_onLive);
    _onLive();
  }

  static const _minStepM = 8.0;

  /// A hole this long means recording was paused: no line across it.
  static const _gap = Duration(minutes: 2);

  final RecorderController _recorder;
  String? _sessionId;
  DateTime? _runStart;
  DateTime? _lastTime;
  bool _loading = false;
  List<GeoPoint> _points = [];
  Color color = const Color(0xFF000000);

  /// The same list as long as nothing changes, so that the map is left alone.
  List<TrackLine> lines = const [];

  void _onLive() {
    final live = _recorder.live.value;
    final run = live.segments.where((s) => s.kind == SegmentKind.run).lastOrNull;
    if (live.sessionId != _sessionId || run?.start != _runStart) {
      _sessionId = live.sessionId;
      _runStart = run?.start;
      _load();
      return;
    }
    final last = live.last;
    final onRun = live.segments.lastOrNull?.kind == SegmentKind.run;
    if (_loading || !onRun || last == null || last.time == _lastTime) return;
    if (_add(last)) _show();
  }

  Future<void> _load() async {
    _points = [];
    _lastTime = null;
    _show();
    final id = _sessionId, start = _runStart;
    if (id == null || start == null) return;
    _loading = true;
    final track = await _recorder.currentTrack();
    if (id != _sessionId || start != _runStart) return;
    _loading = false;
    final run = _recorder.live.value.segments.where((s) => s.kind == SegmentKind.run).lastOrNull;
    final end = run?.end ?? start;
    track.where((p) => !p.time.isBefore(start) && !p.time.isAfter(end)).forEach(_add);
    _show();
  }

  bool _add(TrackPoint p) {
    final paused = _lastTime != null && p.time.difference(_lastTime!) > _gap;
    if (paused) _points = [];
    _lastTime = p.time;
    if (_points.isNotEmpty && distanceM(_points.last, p.geo) < _minStepM) return false;
    _points.add(p.geo);
    return true;
  }

  void _show() {
    lines = _points.length < 2 ? const [] : [TrackLine(List.of(_points), color, width: 0.55)];
    notifyListeners();
  }

  @override
  void dispose() {
    _recorder.live.removeListener(_onLive);
    super.dispose();
  }
}
