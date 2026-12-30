import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../services.dart';
import '../theme/colors.dart';
import 'route_mark.dart';
import 'route_strings.dart';

/// Below the map while no start has been chosen.
class StartPanel extends StatelessWidget {
  const StartPanel({super.key, required this.onStartHere, required this.onSaved});

  final VoidCallback? onStartHere;
  final VoidCallback? onSaved;

  @override
  Widget build(BuildContext context) => _Panel(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: ValueListenableBuilder(
        valueListenable: context.services.routes.book,
        builder: (context, book, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            FilledButton.icon(
              onPressed: onStartHere,
              icon: const Icon(Icons.my_location_rounded),
              label: Text(RouteS.startHere),
            ),
            if (book.saved.isNotEmpty)
              OutlinedButton.icon(
                onPressed: onSaved,
                icon: const Icon(Icons.bookmark_outline_rounded),
                label: Text(RouteS.savedRoutes),
              ),
          ],
        ),
      ),
    ),
  );
}

/// How much longer the plan gets with [option].
double? optionSeconds(RoutePlanner planner, RoutePlan plan, RouteOption option, double pace) =>
    switch (planner.add(plan, option.featureId)) {
      null => null,
      final next => next.secondsAt(pace) - plan.secondsAt(pace),
    };

/// The plan in numbers, what can follow, and the way back by one step.
class PlanPanel extends StatelessWidget {
  const PlanPanel({
    super.key,
    required this.plan,
    required this.options,
    required this.planner,
    required this.onAdd,
    required this.onUndo,
    required this.onFinish,
  });

  final RoutePlan plan;
  final List<RouteOption> options;
  final RoutePlanner planner;
  final void Function(String featureId) onAdd;
  final VoidCallback onUndo;
  final VoidCallback? onFinish;

  @override
  Widget build(BuildContext context) {
    final admin = context.services.group.view.value.me?.admin ?? false;
    final pace = context.services.sessions.pace;
    final sofar = plan.secondsAt(pace);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (plan.steps.isNotEmpty) _Summary(plan: plan, seconds: sofar),
          if (options.isNotEmpty)
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(46) + 34,
              child: ListView.separated(
                // Back at the first one after every choice.
                key: ObjectKey(plan),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                itemCount: options.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) => _OptionButton(
                  option: options[i],
                  seconds: optionSeconds(planner, plan, options[i], pace),
                  onTap: () => onAdd(options[i].featureId),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed: onUndo,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 60),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.undo_rounded),
                    label: Text(RouteS.undoStep),
                  ),
                ),
                if (onFinish != null)
                  Expanded(
                    flex: 3,
                    child: FilledButton(
                      onPressed: onFinish,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 60),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(admin ? RouteS.share : RouteS.save, textAlign: TextAlign.center),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.plan, required this.seconds});

  final RoutePlan plan;
  final double seconds;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fmt = context.fmt;
    final duration = Duration(seconds: seconds.round());
    final hard = plan.aboveLimitM(context.settings.maxDifficulty).entries.firstOrNull;
    final via = plan.steps.last.viaTitles;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(RouteS.count(plan.liftCount, plan.runCount), style: text.titleMedium),
          Text(
            RouteS.about('${fmt.duration(duration)}', fmt.time(uiNow().add(duration))),
            style: text.bodyMedium!.copyWith(color: context.colors.soft),
          ),
          if (via.isNotEmpty)
            Text(
              '${plan.steps.last.title} ${RouteS.via(via)}',
              style: text.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (hard != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: HardNote(
                difficulty: hard.key,
                metres: hard.value,
                ungroomed: plan.skiRoutesUngroomed,
              ),
            ),
        ],
      ),
    );
  }
}

/// A lift or piste to add with one tap.
class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.option, required this.seconds, required this.onTap});

  final RouteOption option;
  final double? seconds;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: context.colors.sunken,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        // The same yellow rim as on the map.
        side: const BorderSide(color: SkiColors.go, width: 3),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
          child: Row(
            spacing: 10,
            children: [
              RouteMark(piste: option.piste, down: option.down),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      stepTitle(lift: option.lift, piste: option.piste, down: option.down),
                      style: text.titleSmall!.copyWith(height: 1.2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (seconds case final s?)
                      Text(
                        context.fmt.minutes(Duration(seconds: s.round())),
                        style: text.bodySmall!.copyWith(height: 1.2),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    elevation: 8,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(top: false, child: child),
  );
}
