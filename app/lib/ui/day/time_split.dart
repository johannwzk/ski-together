import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/measure_text.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// How the day divides into skiing, lifts and rest.
class TimeSplit extends StatelessWidget {
  const TimeSplit({super.key, required this.stats});

  final TrackStats stats;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fmt = context.fmt;
    final parts = [
      (S.skiing, stats.skiTime, c.run),
      (S.lifts, stats.liftTime, c.lift),
      (S.rest, stats.restTime, c.rest),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 16,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 2,
            children: [
              for (final (_, time, color) in parts)
                if (time > Duration.zero)
                  Expanded(
                    flex: time.inSeconds,
                    child: ColoredBox(color: color),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        StatRow([
          for (final (label, time, color) in parts)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 6, height: 44, color: color),
                const SizedBox(width: 10),
                Expanded(child: Stat(label, fmt.duration(time), size: 26)),
              ],
            ),
        ]),
      ],
    );
  }
}
