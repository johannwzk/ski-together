import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../services.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'route_strings.dart';

/// An arrow for a lift, the number in its colour for a piste.
class RouteMark extends StatelessWidget {
  const RouteMark({super.key, this.piste, this.down = false, this.size = 40, this.faded = false});

  final Piste? piste;

  /// Riding a lift down.
  final bool down;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final piste = this.piste;
    final fill = faded
        ? c.rest
        : piste == null
        ? c.ink
        : difficultyColor(piste.difficulty, dark: context.isDark);
    final ink = faded || piste != null ? inkOn(fill) : c.surface;
    final ref = piste?.ref;
    return Container(
      height: size,
      constraints: BoxConstraints(minWidth: size, maxWidth: size * 1.8),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(piste == null ? 10 : size / 2),
        border: piste != null && context.isDark ? Border.all(color: c.soft, width: 1.5) : null,
      ),
      child: Center(
        widthFactor: 1,
        child: ref == null
            ? Icon(
                piste != null
                    ? Icons.downhill_skiing_rounded
                    : down
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                size: size * 0.62,
                color: ink,
              )
            : FittedBox(
                child: Text(
                  ref,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: size * 0.46),
                ),
              ),
      ),
    );
  }
}

/// Says that a way goes over pistes harder than wanted.
class HardNote extends StatelessWidget {
  const HardNote({
    super.key,
    required this.difficulty,
    required this.metres,
    required this.ungroomed,
  });

  final Difficulty difficulty;
  final double metres;

  /// Whether the map says so, where it is a ski route.
  final bool ungroomed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: context.colors.warnFill,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      spacing: 10,
      children: [
        Icon(Icons.warning_amber_rounded, color: context.colors.warnInk),
        Expanded(
          child: Text(
            RouteS.hard('${context.fmt.distance(metres)}', difficulty, ungroomed: ungroomed),
            style: Theme.of(context).textTheme.titleSmall!.copyWith(color: context.colors.warnInk),
          ),
        ),
      ],
    ),
  );
}

/// "Versingbahn", "Piste 31" or "Gondola down".
String stepTitle({Lift? lift, Piste? piste, bool down = false}) => lift == null
    ? pisteTitle(piste!)
    : down
    ? RouteS.down(liftTitle(lift))
    : liftTitle(lift);

/// Steps that are one stop in the list, by their first and last number.
typedef StepGroup = ({int first, int last});

extension StepGroups on RoutePlan {
  /// Many pistes are mapped in sections. For people skiing them they are one.
  List<StepGroup> get groups {
    final starts = [
      for (final (i, step) in steps.indexed)
        if (i == 0 || !step.goesOnFrom(steps[i - 1])) i,
    ];
    return [
      for (final (i, first) in starts.indexed)
        (first: first, last: (starts.elementAtOrNull(i + 1) ?? steps.length) - 1),
    ];
  }
}

extension RouteStepTitle on RouteStep {
  /// Whether this is the next section of the same piste.
  bool goesOnFrom(RouteStep before) =>
      piste != null &&
      before.piste != null &&
      label.isNotEmpty &&
      title == before.title &&
      viaTitles.isEmpty;

  String get title => isPlace ? label : stepTitle(lift: lift, piste: piste, down: down);

  /// Lifts and pistes on the way there that nobody has picked.
  List<String> get viaTitles =>
      {for (final part in filledIn) stepTitle(lift: part.lift, piste: part.piste)}.toList();
}
