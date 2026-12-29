import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/measure_text.dart';
import '../common/profile_chart.dart';
import '../common/sheets.dart';
import '../common/scale_legend.dart';
import '../format.dart';
import '../route/route_here_button.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/map_colors.dart';
import 'layers_sheet.dart';

class PisteSheet extends StatelessWidget {
  const PisteSheet({super.key, required this.piste, required this.onRoute, this.find});

  final Piste piste;
  final VoidCallback onRoute;

  /// The whole piste, when it is about more than this section.
  final Find? find;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final ref = find?.ref ?? piste.ref;
    final name = find == null ? piste.name : find!.name;
    final title = ref == null ? name ?? S.unnamedPiste : S.pisteNumber(ref);
    final header = SheetHeader(
      title,
      leading: DifficultyMark(piste.difficulty, size: 44, label: ref),
      text: [
        S.difficulties[piste.difficulty]!,
        if (name != null && name != ref && name != title) name,
      ].join(', '),
    );
    final route = RouteHereButton(onPressed: onRoute);
    // The outline of an area says nothing about its length.
    if (piste.isArea) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, route]);
    }
    if ((find?.sections.length ?? 1) > 1) return _whole(context, header, find!.sections, route);
    final slope = pisteSlope(piste);
    final profile = piste.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        StatRow([
          Stat(S.length, fmt.distance(lineLengthM(piste.line)), size: 38),
          Stat(
            S.vertical,
            fmt.ele(profile.length < 2 ? null : (profile.first - profile.last).abs()),
            size: 38,
          ),
        ]),
        const SizedBox(height: 18),
        route,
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

  /// Sections may run beside each other, so there is no length and no profile.
  Widget _whole(BuildContext context, Widget header, List<Piste> sections, Widget route) {
    final heights = [for (final s in sections) ...s.profile];
    final steepest = [for (final s in sections) ?pisteSlope(s)?.maxDeg];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (heights.isEmpty || steepest.isEmpty)
          Text(S.noProfile, style: Theme.of(context).textTheme.bodyMedium)
        else
          StatRow([
            Stat(
              S.vertical,
              context.fmt.ele(heights.reduce(math.max) - heights.reduce(math.min)),
              size: 38,
            ),
            _Slope(S.steepest, steepest.reduce(math.max)),
          ]),
        const SizedBox(height: 18),
        route,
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
