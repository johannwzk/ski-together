import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/measure_text.dart';
import '../format.dart';
import '../recording/live_now.dart';
import '../recording/recording_notes.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/theme.dart';

/// Speed, steepness and altitude across the top of the map while recording, or
/// that it is paused.
class QuickStats extends StatelessWidget {
  const QuickStats({super.key, required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    if (live.status == RecorderStatus.paused) return PausedBand(live: live);
    final last = live.current;
    final top = live.liftTopAt;
    return HeaderBlock(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: StatRow([
            Stat(live.gpsOk ? S.speed : S.noGps, fmt.speed(last?.speed), size: 42),
            top != null
                ? Stat(S.topIn, _untilTop(top), size: 42)
                : Stat(S.steepness, fmt.slope(live.currentSlope), size: 42),
            Stat(S.altitude, fmt.ele(last?.ele), size: 42),
          ]),
        ),
      ),
    );
  }

  Measure _untilTop(DateTime top) {
    final s = top.difference(uiNow()).inSeconds;
    return Measure('${(s / 60).ceil().clamp(0, 99)}', 'min');
  }
}
