import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';

/// Key to a [ColorScale]: the colours in one bar with round values below them.
class ScaleLegend extends StatelessWidget {
  const ScaleLegend(this.scale, {super.key});

  final ColorScale scale;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt, speed = identical(scale, speedScale);
    double shown(double value) => speed ? fmt.speedValue(value) : fmt.slopeValue(value);
    final first = shown(scale.at.first), last = shown(scale.at.last);
    final style = Theme.of(context).textTheme.labelMedium!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScaleBar(scale),
        const SizedBox(height: 3),
        LayoutBuilder(
          builder: (context, box) {
            // Neither the values nor the unit at the end may touch.
            final room = MediaQuery.textScalerOf(context).scale(34);
            // Percent get closer to each other the steeper it is.
            double left(num v) => speed
                ? (v - first) / (last - first) * box.maxWidth
                : (fmt.slopeDeg(v) - scale.at.first) /
                      (scale.at.last - scale.at.first) *
                      box.maxWidth;
            final step = [
              10,
              20,
              30,
              50,
            ].firstWhere((s) => left(last) - left(last - s) >= room, orElse: () => 50);
            final end = speed ? last - (last - first) * room * 1.5 / box.maxWidth : last + 0.5;
            final ticks = [for (var v = (first / step).ceil() * step; v <= end; v += step) v];
            return SizedBox(
              height: MediaQuery.textScalerOf(context).scale(style.fontSize! * 1.35),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final v in ticks)
                    Positioned(
                      left: left(v),
                      child: FractionalTranslation(
                        translation: const Offset(-0.5, 0),
                        child: Text(
                          speed ? '$v' : '$v${fmt.slopeUnit}',
                          style: style,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  if (speed) Positioned(right: 0, child: Text(fmt.speedUnit, style: style)),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class ScaleBar extends StatelessWidget {
  const ScaleBar(this.scale, {super.key, this.height = 10});

  final ColorScale scale;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(height / 2),
      gradient: LinearGradient(
        colors: context.isDark ? scale.dark : scale.light,
        stops: [for (final v in scale.at) (v - scale.at.first) / (scale.at.last - scale.at.first)],
      ),
    ),
  );
}

/// The colours to choose from for steepness, each as a bar.
class SteepnessChooser extends StatelessWidget {
  const SteepnessChooser({super.key, this.onChosen});

  /// After the choice was saved.
  final VoidCallback? onChosen;

  @override
  Widget build(BuildContext context) {
    final store = context.services.settings, chosen = context.settings.steepness;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: colors, value: name) in S.steepnessColors.entries)
          Semantics(
            selected: colors == chosen,
            button: true,
            child: InkWell(
              onTap: () {
                store.update(store.settings.value.copyWith(steepness: colors));
                onChosen?.call();
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Icon(
                      colors == chosen ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: colors == chosen ? c.ink : c.soft,
                    ),
                    const SizedBox(width: 12),
                    Expanded(flex: 5, child: Text(name)),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: ScaleBar(steepnessScale(colors), height: 14)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
