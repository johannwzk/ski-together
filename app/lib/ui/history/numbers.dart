import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// The day in numbers: the ones people tell each other large, the rest as a list.
class Numbers extends StatelessWidget {
  const Numbers({super.key, required this.day});

  final SessionDetail day;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final s = day.summary.stats;
    final lines = [
      (S.avgSkiSpeed, fmt.speed(s.avgSkiSpeed)),
      (S.runs, fmt.count(s.runCount)),
      (S.lifts, fmt.count(s.liftCount)),
      (S.liftDistanceLong, fmt.far(s.liftDistanceM)),
      (S.totalDistanceLong, fmt.far(s.totalDistanceM)),
      (S.ascent, fmt.ele(s.ascentM)),
      (S.highestPoint, fmt.ele(s.maxEle)),
      (S.lowestPoint, fmt.ele(s.minEle)),
      (S.steepestPart, fmt.slope(s.maxSlopeDeg)),
      (S.avgSlope, fmt.slope(s.avgSlopeDeg)),
      (S.recordTime, fmt.duration(s.totalTime)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatRow([
          Stat(S.maxSpeed, fmt.speed(s.maxSpeed), size: 38),
          Stat(S.skiDistance, fmt.far(s.skiDistanceM), size: 38),
          Stat(S.descentLabel, fmt.ele(s.descentM), size: 38),
        ]),
        const SizedBox(height: 14),
        for (final (label, value) in lines)
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: context.colors.line)),
            ),
            child: StatLine(label, value),
          ),
      ],
    );
  }
}
