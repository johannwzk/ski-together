import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../ui/format.dart';
import '../ui/strings.dart';

/// What the recording's notification says while all is well, made to be read in
/// one glance: on a lift only how long it still takes, otherwise two numbers of the day.
class RecordingNotice {
  /// The recorder takes a lift that stands still, or a flat stretch, for a rest.
  static const _stoppedAtMost = Duration(minutes: 10);

  /// Of the line. Whoever rests this far up has got off.
  static const _top = 0.95;

  Lift? _lift;
  DateTime? _onLiftAt;
  double _fraction = 0;
  bool _down = false;
  int? _minutes;

  (String title, String text) look(
    LiveSnapshot live, {
    required SkiMap map,
    required int Function(Lift lift) rideSeconds,
    required Units units,
  }) {
    final at = live.last, activity = live.activity;
    if (at == null) return (S.recording, '');
    if (activity.kind == ActivityKind.lift) {
      final lift = map.liftById[activity.featureId];
      if (lift != null && lift.id != _lift?.id) {
        _lift = lift;
        _minutes = null;
      }
      _onLiftAt = at.time;
    }
    final lift = _lift;
    if (lift != null) {
      final seconds = rideSeconds(lift);
      final progress = liftProgress(lift, at.geo, at.time, rideSeconds: seconds);
      if (!_isOver(activity.kind, at.time, progress?.fraction)) {
        // While it stands still, only what was known before tells.
        if (activity.kind == ActivityKind.lift) {
          _down =
              activity.down || ridesDown(lift, at.geo, _since(activity, at), rideSeconds: seconds);
        }
        _fraction = progress?.fraction ?? 0;
        // Counted from the last position, so it stands still when the lift does.
        final left = _down ? null : progress?.topAt.difference(at.time);
        return _onLift(lift, left);
      }
      _lift = null;
      _minutes = null;
    }
    return activity.kind == ActivityKind.lift
        ? (S.onALift, '')
        : (S.recording, dayNumbers(live.stats, units));
  }

  static Duration? _since(Activity activity, TrackPoint at) =>
      activity.since == null ? null : at.time.difference(activity.since!);

  bool _isOver(ActivityKind kind, DateTime now, double? fraction) {
    if (kind == ActivityKind.lift) return false;
    if (fraction == null || fraction > _top) return true;
    // A lift that dips looks like a run for a moment, but goes on along its line.
    if (kind == ActivityKind.run) return fraction <= _fraction;
    return now.difference(_onLiftAt!) > _stoppedAtMost;
  }

  (String, String) _onLift(Lift lift, Duration? left) {
    final name = liftTitle(lift);
    if (left == null) return (S.onLift(name), '');
    final seconds = left.inSeconds;
    final minutes = seconds <= 60 ? 0 : (seconds / 60).ceil();
    final shown = _minutes;
    // Never back up by a minute, which is only the GPS.
    if (shown == null || minutes < shown || minutes > shown + 1) _minutes = minutes;
    return (_minutes == 0 ? S.noticeAlmostUp : S.noticeToTheTop(_minutes!), name);
  }
}

/// How far and how fast, the numbers that people compare.
String dayNumbers(TrackStats s, Units units) {
  if (s.skiDistanceM < 100) return '';
  final fmt = Fmt(units);
  return S.noticeNumbers(
    '${fmt.far(s.skiDistanceM)}',
    s.maxSpeed == null ? null : '${fmt.speed(s.maxSpeed)}',
  );
}
