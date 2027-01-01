import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/hideable.dart';
import '../common/measure_text.dart';
import '../common/one_line.dart';
import '../format.dart';
import '../recording/live_now.dart';
import '../recording/recording_notes.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/theme.dart';

/// Speed, steepness and altitude across the top of the map while recording, or
/// that it is paused. When they are hidden only the time to the top of a lift,
/// see [isNeeded].
class QuickStats extends StatelessWidget {
  const QuickStats({super.key, required this.live});

  final LiveSnapshot live;

  static bool _numbers(BuildContext context) =>
      context.shows(ShownPart.onMap) &&
      (context.shows(ShownPart.speed) ||
          context.shows(ShownPart.steepness) ||
          context.shows(ShownPart.altitude));

  /// Whether there is anything to say, so that otherwise the map has the room.
  static bool isNeeded(BuildContext context, LiveSnapshot live) => switch (live.status) {
    RecorderStatus.idle => false,
    RecorderStatus.paused => true,
    RecorderStatus.recording => _numbers(context) || !live.gpsOk || live.liftTopAt != null,
  };

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    if (live.status == RecorderStatus.paused) return PausedBand(live: live);
    final last = live.current;
    final top = live.liftTopAt, speed = context.shows(ShownPart.speed);
    final numbers = _numbers(context) && (speed || live.gpsOk);
    final header = HeaderBlock(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: !numbers
              ? _TopOnly(top == null || !live.gpsOk ? null : _untilTop(top))
              : StatRow([
                  if (speed) Stat(live.gpsOk ? S.speed : S.noGps, fmt.speed(last?.speed), size: 42),
                  if (top != null)
                    Stat(S.topIn, _untilTop(top), size: 42)
                  else if (context.shows(ShownPart.steepness))
                    Stat(S.steepness, fmt.slope(live.currentSlope), size: 42),
                  if (context.shows(ShownPart.altitude))
                    Stat(S.altitude, fmt.ele(last?.ele), size: 42),
                ]),
        ),
      ),
    );
    return numbers ? Hideable(ShownPart.onMap, child: header) : header;
  }

  Measure _untilTop(DateTime top) {
    final s = top.difference(uiNow()).inSeconds;
    return Measure('${(s / 60).ceil().clamp(0, 99)}', 'min');
  }
}

/// All that is said without the numbers: when the lift is at the top, or that
/// there is no position.
class _TopOnly extends StatelessWidget {
  const _TopOnly(this.time);

  final Measure? time;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge;
    return Row(
      children: [
        Flexible(child: OneLine(time == null ? S.noGps : S.topIn, style: style)),
        if (time case final time?) ...[const SizedBox(width: 12), MeasureText(time, size: 42)],
      ],
    );
  }
}
