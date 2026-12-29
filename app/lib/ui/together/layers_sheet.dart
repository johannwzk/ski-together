import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../common/scale_legend.dart';
import '../map/map_scene.dart';
import '../services.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';

/// Chooses what the piste colours mean, and explains them.
class LayersSheet extends StatelessWidget {
  const LayersSheet({super.key, required this.value});

  final PisteColoring value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.colorPistes),
      _Choice(
        title: S.byDifficulty,
        selected: value == PisteColoring.difficulty,
        onTap: () => Navigator.pop(context, PisteColoring.difficulty),
        child: Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [for (final d in S.difficultyColors.keys) _DifficultyKey(d)],
        ),
      ),
      const SizedBox(height: 12),
      _Choice(
        title: S.bySteepness,
        selected: value == PisteColoring.steepness,
        onTap: () => Navigator.pop(context, PisteColoring.steepness),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(S.steepnessNote),
            const SizedBox(height: 14),
            ScaleLegend(steepnessScale(context.settings.steepness)),
            const SizedBox(height: 6),
            SteepnessChooser(onChosen: () => Navigator.pop(context, PisteColoring.steepness)),
          ],
        ),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: context.settings.fadeHarder,
        onChanged: (fade) {
          final store = context.services.settings;
          store.update(store.settings.value.copyWith(fadeHarder: fade));
        },
        title: Text(S.fadeHarder),
      ),
      if (context.settings.fadeHarder) const HardestPiste(),
    ],
  );
}

class _DifficultyKey extends StatelessWidget {
  const _DifficultyKey(this.difficulty);

  final Difficulty difficulty;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DifficultyMark(difficulty),
      const SizedBox(width: 8),
      Text(S.difficulties[difficulty]!),
    ],
  );
}

/// A dot in the colour of the piste.
class DifficultyMark extends StatelessWidget {
  const DifficultyMark(this.difficulty, {super.key, this.size = 16, this.label});

  final Difficulty difficulty;
  final double size;

  /// Piste number inside the dot.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final fill = difficultyColor(difficulty, dark: context.isDark);
    return Container(
      height: size,
      width: label == null ? size : null,
      constraints: BoxConstraints(minWidth: size),
      padding: label == null ? null : const EdgeInsets.symmetric(horizontal: 9),
      alignment: label == null ? null : Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(size / 2),
        border: context.isDark ? Border.all(color: context.colors.soft, width: 1.5) : null,
      ),
      child: label == null
          ? null
          : Text(
              label!,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: inkOn(fill),
                fontWeight: FontWeight.w700,
                fontSize: size * 0.46,
              ),
            ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? c.ink : c.line, width: selected ? 2.5 : 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                  Icon(
                    selected ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: selected ? c.ink : c.soft,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DefaultTextStyle.merge(style: Theme.of(context).textTheme.bodySmall, child: child),
            ],
          ),
        ),
      ),
    );
  }
}
