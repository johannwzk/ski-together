import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/measure_text.dart';
import '../common/profile_chart.dart';
import '../common/sheets.dart';
import '../common/scale_legend.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/map_colors.dart';
import 'layers_sheet.dart';

class PisteSheet extends StatelessWidget {
  const PisteSheet({super.key, required this.piste});

  final Piste piste;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final title = pisteTitle(piste);
    final slope = pisteSlope(piste);
    final profile = piste.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title,
          leading: DifficultyMark(piste.difficulty, size: 44, label: piste.ref),
          text: [
            S.difficulties[piste.difficulty]!,
            if (piste.name != null && piste.name != piste.ref && piste.name != title) piste.name!,
          ].join(', '),
        ),
        StatRow([
          Stat(S.length, fmt.distance(lineLengthM(piste.line)), size: 38),
          Stat(
            S.vertical,
            fmt.ele(profile.length < 2 ? null : (profile.first - profile.last).abs()),
            size: 38,
          ),
        ]),
        const SizedBox(height: 20),
        if (slope == null || profile.length < 2)
          Text(S.noProfile, style: text.bodyMedium)
        else ...[
          StatRow([_Slope(S.average, slope.avgDeg), _Slope(S.steepest, slope.maxDeg)]),
          const SizedBox(height: 22),
          Text(S.steepnessAlong, style: text.titleSmall),
          const SizedBox(height: 10),
          ProfileChart(
            heights: profile,
            lengthM: lineLengthM(piste.line),
            stepsDeg: [
              for (var i = 0; i + 1 < profile.length; i++)
                slope.stepsDeg[((i + 0.5) * piste.profileStepM / slope.stepM).floor().clamp(
                  0,
                  slope.stepsDeg.length - 1,
                )],
            ],
          ),
          const SizedBox(height: 10),
          ScaleLegend(steepnessScale(context.settings.steepness)),
          const SizedBox(height: 10),
          Text(S.steepnessNote, style: text.bodySmall),
        ],
      ],
    );
  }
}

/// Degrees large, percent behind it, because people know one or the other.
class _Slope extends StatelessWidget {
  const _Slope(this.label, this.deg);

  final String label;
  final double deg;

  @override
  Widget build(BuildContext context) =>
      Stat('$label, ${Fmt.percent(deg)}', context.fmt.slope(deg), size: 38);
}
