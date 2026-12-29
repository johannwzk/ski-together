import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';

/// The day in numbers: the ones people tell each other large, the rest smaller.
class Numbers extends StatelessWidget {
  const Numbers({super.key, required this.day});

  final SessionDetail day;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final s = day.summary.stats;
    final rest = [
      (S.avgSkiSpeed, fmt.speed(s.avgSkiSpeed)),
      (S.runs, fmt.count(s.runCount)),
      (S.lifts, fmt.count(s.liftCount)),
      (S.steepestPart, fmt.slope(s.maxSlopeDeg)),
      (S.avgSlope, fmt.slope(s.avgSlopeDeg)),
      (S.ascent, fmt.ele(s.ascentM)),
      (S.liftDistanceLong, fmt.far(s.liftDistanceM)),
      (S.totalDistanceLong, fmt.far(s.totalDistanceM)),
      (S.recordTime, fmt.duration(s.totalTime)),
      (S.highestPoint, fmt.ele(s.maxEle)),
      (S.lowestPoint, fmt.ele(s.minEle)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        StatRow([
          Stat(S.maxSpeed, fmt.speed(s.maxSpeed), size: 34),
          Stat(S.skiDistance, fmt.far(s.skiDistanceM), size: 34),
          Stat(S.descentLabel, fmt.ele(s.descentM), size: 34),
        ]),
        for (var i = 0; i < rest.length; i += 3)
          StatRow([
            for (var k = i; k < i + 3; k++)
              if (k < rest.length)
                _SmallStat(rest[k].$1, rest[k].$2)
              else
                const SizedBox.shrink(),
          ]),
      ],
    );
  }
}

/// Like [Stat], but smaller and with room for a long label.
class _SmallStat extends StatelessWidget {
  const _SmallStat(this.label, this.measure);

  final String label;
  final Measure measure;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $measure',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        MeasureText(measure, size: 22),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}
