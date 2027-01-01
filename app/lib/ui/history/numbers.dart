import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/hideable.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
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
    final speed = context.shows(ShownPart.speed),
        distance = context.shows(ShownPart.distance),
        descent = context.shows(ShownPart.descent),
        steepness = context.shows(ShownPart.steepness),
        altitude = context.shows(ShownPart.altitude);
    final first = [
      if (speed) (ShownPart.speed, S.maxSpeed, fmt.speed(s.maxSpeed)),
      if (distance) (ShownPart.distance, S.skiDistance, fmt.far(s.skiDistanceM)),
      if (descent) (ShownPart.descent, S.descentLabel, fmt.ele(s.descentM)),
    ];
    final rest = [
      if (speed) (ShownPart.speed, S.avgSkiSpeed, fmt.speed(s.avgSkiSpeed)),
      if (descent) ...[
        (ShownPart.descent, S.runs, fmt.count(s.runCount)),
        (ShownPart.descent, S.lifts, fmt.count(s.liftCount)),
      ],
      if (steepness) ...[
        (ShownPart.steepness, S.steepestPart, fmt.slope(s.maxSlopeDeg)),
        (ShownPart.steepness, S.avgSlope, fmt.slope(s.avgSlopeDeg)),
      ],
      if (descent) (ShownPart.descent, S.ascent, fmt.ele(s.ascentM)),
      if (distance) ...[
        (ShownPart.distance, S.liftDistanceLong, fmt.far(s.liftDistanceM)),
        (ShownPart.distance, S.totalDistanceLong, fmt.far(s.totalDistanceM)),
      ],
      if (context.shows(ShownPart.time)) (ShownPart.time, S.recordTime, fmt.duration(s.totalTime)),
      if (altitude) ...[
        (ShownPart.altitude, S.highestPoint, fmt.ele(s.maxEle)),
        (ShownPart.altitude, S.lowestPoint, fmt.ele(s.minEle)),
      ],
    ];
    if (first.isEmpty && rest.isEmpty) return const SizedBox.shrink();
    return Section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (first.isNotEmpty)
            StatRow([
              for (final (part, label, measure) in first)
                Hideable(part, child: Stat(label, measure, size: 34)),
            ]),
          for (var i = 0; i < rest.length; i += 3)
            StatRow([
              for (final (part, label, measure) in rest.skip(i).take(3))
                Hideable(part, child: _SmallStat(label, measure)),
              for (var k = rest.length; k < i + 3; k++) const SizedBox.shrink(),
            ]),
        ],
      ),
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
