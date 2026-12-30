import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:ski_core/ski_core.dart';

import 'day_track.dart';

/// How a day passes in a replay: runs calmly, lifts quickly, breaks not at all.
class ReplayPlan {
  /// The whole day in 20 to 60 seconds, or [only] one run or lift in 8 to 30.
  factory ReplayPlan(DayTrack day, {int? only}) {
    final active = [
      for (final (i, s) in day.segments.indexed)
        if (only == null ? s.kind != SegmentKind.rest : i == only)
          if (day.endOf(i) > day.startOf(i))
            (
              from: day.startOf(i),
              to: day.endOf(i),
              weight: only == null && s.kind == SegmentKind.lift ? 1 / _liftHaste : 1.0,
            ),
    ];
    final total = active.fold(0.0, (sum, a) => sum + (a.to - a.from) * a.weight);
    if (total == 0) return const ReplayPlan._([]);
    final length = only == null ? (total / 100).clamp(20.0, 60.0) : (total / 15).clamp(8.0, 30.0);
    var at = 0.0;
    return ReplayPlan._([
      for (final a in active)
        _Stretch(a.from, a.to, at, at += (a.to - a.from) * a.weight * length / total),
    ]);
  }

  const ReplayPlan._(this._stretches);

  static const _liftHaste = 4;

  final List<_Stretch> _stretches;

  bool get isEmpty => _stretches.isEmpty;

  /// Seconds a replay takes.
  double get length => isEmpty ? 0 : _stretches.last.playedTo;

  /// The moment of the day after [played] seconds of the replay.
  double momentAt(double played) {
    final s = _stretches.firstWhere((s) => played < s.playedTo, orElse: () => _stretches.last);
    final part = (played - s.playedFrom) / (s.playedTo - s.playedFrom);
    return s.from + part.clamp(0.0, 1.0) * (s.to - s.from);
  }

  /// Where a replay from [moment] starts; from a break with what comes after it.
  double playedAt(double moment) {
    final s = _stretches.where((s) => moment < s.to).firstOrNull;
    if (s == null) return length;
    final part = (moment - s.from) / (s.to - s.from);
    return s.playedFrom + part.clamp(0.0, 1.0) * (s.playedTo - s.playedFrom);
  }
}

class _Stretch {
  const _Stretch(this.from, this.to, this.playedFrom, this.playedTo);

  final double from, to;
  final double playedFrom, playedTo;
}

/// Moves the shared [cursor] through a day by itself. Whoever else moves it, a
/// finger on the slider or in the charts, stops the replay there.
class Replay extends ChangeNotifier {
  Replay({required TickerProvider vsync, required this.cursor, required this._plan}) {
    _ticker = vsync.createTicker(_tick);
    cursor.addListener(_moved);
  }

  static const speeds = [1.0, 2.0, 4.0, 0.5];

  final ValueNotifier<double> cursor;
  late final Ticker _ticker;

  ReplayPlan get plan => _plan;
  ReplayPlan _plan;
  set plan(ReplayPlan plan) {
    _plan = plan;
    pause();
  }

  double get speed => _speed;
  double _speed = speeds.first;

  bool get playing => _ticker.isActive;

  var _played = 0.0;
  var _last = Duration.zero;
  var _moving = false;

  void toggle() => playing ? pause() : play();

  void play() {
    if (playing || _plan.isEmpty) return;
    _played = _plan.playedAt(cursor.value);
    if (_played >= _plan.length - 0.05) _played = 0;
    _last = Duration.zero;
    _ticker.start();
    notifyListeners();
  }

  void pause() {
    if (!playing) return;
    _ticker.stop();
    notifyListeners();
  }

  void nextSpeed() {
    _speed = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    notifyListeners();
  }

  void _tick(Duration elapsed) {
    // A hidden page or a stutter must not make it leap.
    final step = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = elapsed;
    _played += step * _speed;
    _moving = true;
    cursor.value = _plan.momentAt(_played);
    _moving = false;
    if (_played >= _plan.length) pause();
  }

  void _moved() {
    if (!_moving) pause();
  }

  @override
  void dispose() {
    cursor.removeListener(_moved);
    _ticker.dispose();
    super.dispose();
  }
}
