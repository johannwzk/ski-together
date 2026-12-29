import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/measure_text.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// Speed, steepness and altitude across the top of the map while recording.
class QuickStats extends StatelessWidget {
  const QuickStats({super.key, required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final paused = live.status == RecorderStatus.paused;
    final last = paused ? null : live.last;
    final top = live.liftTopAt;
    return Container(
      color: context.colors.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: StatRow([
            Stat(
              paused ? S.paused : (live.gpsOk ? S.speed : S.noGps),
              fmt.speed(last?.speed),
              size: 42,
            ),
            top != null && !paused
                ? Stat(S.topIn, _untilTop(top), size: 42)
                : Stat(S.steepness, fmt.slope(paused ? null : live.slopeDeg), size: 42),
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
