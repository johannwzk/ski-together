import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';

/// Key to a [ColorSteps] scale: one bar, limits written at the borders, only
/// every second one where space is short.
class StepLegend extends StatelessWidget {
  const StepLegend(this.steps, {super.key});

  final ColorSteps steps;

  @override
  Widget build(BuildContext context) {
    final colors = steps.colors(dark: context.isDark);
    final labels = stepLabels(steps, context.fmt);
    final style = Theme.of(context).textTheme.labelMedium;
    return LayoutBuilder(
      builder: (context, box) {
        final step = MediaQuery.textScalerOf(context).scale(36);
        final every = (step * colors.length / box.maxWidth).ceil();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, color) in colors.indexed)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 10, color: color),
                    const SizedBox(height: 3),
                    Text(
                      i % every == 0 ? labels[i] : '',
                      style: style,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 13),
              child: Text(stepUnit(steps, context.fmt), style: style),
            ),
          ],
        );
      },
    );
  }
}
