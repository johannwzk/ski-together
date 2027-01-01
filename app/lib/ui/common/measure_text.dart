import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'one_line.dart';

/// No gap between the number and the unit.
bool _attached(Measure m) => m.unit == '°' || m.unit == '%';

/// A large number with its unit set small behind it, shrinking before it clips.
class MeasureText extends StatelessWidget {
  const MeasureText(this.measure, {super.key, this.size = 40, this.color});

  final Measure measure;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.colors.ink;
    final attached = _attached(measure);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: measure.value,
              style: SkiText.digits(size, color: ink),
            ),
            if (measure.unit.isNotEmpty)
              TextSpan(
                text: attached ? measure.unit : '\u2009${measure.unit}',
                style: attached
                    ? SkiText.digits(size, color: ink)
                    : SkiText.digits(
                        (size * 0.46).clamp(15, 30),
                        color: color ?? context.colors.soft,
                      ),
              ),
          ],
        ),
        maxLines: 1,
        // Large enough as they are, and side by side they have to stay the same size.
        textScaler: size < 36 ? null : TextScaler.noScaling,
      ),
    );
  }
}

/// A number with its label underneath.
class Stat extends StatelessWidget {
  const Stat(this.label, this.measure, {super.key, this.size = 30});

  final String label;
  final Measure measure;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $measure',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        MeasureText(measure, size: size),
        const SizedBox(height: 4),
        OneLine(
          label,
          style: Theme.of(context).textTheme.labelMedium,
          alignment: Alignment.centerLeft,
        ),
      ],
    ),
  );
}

/// Numbers side by side in equal columns.
class StatRow extends StatelessWidget {
  const StatRow(this.stats, {super.key});

  final List<Widget> stats;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, s) in stats.indexed) ...[
        if (i > 0) const SizedBox(width: 16),
        Expanded(child: s),
      ],
    ],
  );
}

/// Label left, value right: one line of a list of numbers.
class StatLine extends StatelessWidget {
  const StatLine(this.label, this.measure, {super.key});

  final String label;
  final Measure measure;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: context.colors.soft),
          ),
        ),
        const SizedBox(width: 12),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: measure.value,
                style: SkiText.digits(24, color: context.colors.ink),
              ),
              if (measure.unit.isNotEmpty)
                TextSpan(
                  text: _attached(measure) ? measure.unit : '\u2009${measure.unit}',
                  style: SkiText.digits(16, color: context.colors.soft),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
