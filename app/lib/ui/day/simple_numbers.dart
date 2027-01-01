import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/hideable.dart';
import '../common/measure_text.dart';
import '../common/one_line.dart';
import '../common/section.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// All that the simple mode says about a day: the top speed and the distance, or one of them.
class SimpleNumbers extends StatelessWidget {
  const SimpleNumbers({super.key, required this.stats, this.room = double.infinity});

  final TrackStats stats;

  /// The height for both; the numbers get smaller before one has to be scrolled to.
  final double room;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final small = Theme.of(context).textTheme.titleLarge!.copyWith(color: context.colors.soft);
    final around = 58 + MediaQuery.textScalerOf(context).scale(small.fontSize! * small.height!);
    final size = math.max(48.0, math.min(104.0, ((room - 12) / 2 - around) / 1.1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (part, label, measure) in [
          (ShownPart.speed, S.maxSpeed, fmt.speed(stats.maxSpeed)),
          (ShownPart.distance, S.skiDistance, fmt.far(stats.skiDistanceM)),
        ])
          if (context.shows(part))
            Hideable(
              part,
              child: Section(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Semantics(
                  label: '$label $measure',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OneLine(label, style: small),
                      const SizedBox(height: 8),
                      MeasureText(measure, size: size),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
