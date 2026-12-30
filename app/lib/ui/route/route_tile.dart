import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../theme/colors.dart';
import 'back_page.dart';
import 'plan_page.dart';
import 'remove_route.dart';
import 'route_mark.dart';
import 'route_page.dart';
import 'route_strings.dart';
import 'route_watch.dart';

/// The route of the day in the panel: what comes next, and when. Nothing
/// without a route.
class RouteTile extends StatelessWidget {
  const RouteTile({super.key});

  @override
  Widget build(BuildContext context) {
    final watch = RouteScope.of(context);
    final route = watch.route;
    if (route == null) return const SizedBox.shrink();
    void open() => RoutePage.open(context, watch);
    void remove() => removeRoute(context, watch);
    void ask() => askToRemoveRoute(context, watch);
    const icon = Icon(Icons.route_rounded, size: 28);
    final forecast = watch.forecast;
    if (forecast == null) {
      return _Tile(
        icon: icon,
        title: route.name,
        text: watch.isLoading ? RouteS.loading : RouteS.unknown,
        onTap: open,
        onRemove: remove,
        onLongPress: ask,
      );
    }
    final fmt = context.fmt;
    if (forecast.isDone) {
      return _Tile(
        icon: icon,
        title: RouteS.done,
        text: route.name,
        onTap: open,
        onRemove: remove,
        onLongPress: ask,
      );
    }
    final steps = watch.track!.plan.steps;
    final begun = forecast.metres > 0;
    final next = begun
        ? watch.track!.plan.groups.where((group) => group.first > forecast.step).firstOrNull?.first
        : 0;
    final isLast = next == null;
    final step = steps[next ?? steps.length - 1];
    return Column(
      children: [
        _Tile(
          icon: RouteMark(piste: step.piste, down: step.down, size: 36),
          title: isLast
              ? RouteS.last(step.title)
              : begun
              ? RouteS.next(step.title)
              : RouteS.first(step.title),
          text: RouteS.until(route.name, fmt.time(forecast.end)),
          trailing: isLast ? null : fmt.time(forecast.startOf(next)),
          onTap: open,
          onRemove: remove,
          onLongPress: ask,
        ),
        if (watch.isStray)
          _Tile(
            icon: const Icon(Icons.u_turn_left_rounded, size: 28),
            title: backTitle(watch),
            color: context.colors.warnFill,
            ink: context.colors.warnInk,
            onTap: () => BackPage.open(context, watch),
          ),
      ],
    );
  }
}

/// The way into the planner, and back to a group's route taken off the map.
class PlanRouteButton extends StatelessWidget {
  const PlanRouteButton({super.key});

  @override
  Widget build(BuildContext context) {
    final watch = RouteScope.of(context);
    final routes = context.services.routes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (watch.hidden != null)
          OutlinedButton.icon(
            onPressed: () => routes.update(routes.book.value.showAll()),
            icon: const Icon(Icons.visibility_outlined),
            label: Text(RouteS.showGroups),
          ),
        OutlinedButton.icon(
          onPressed: () => PlanPage.open(context, watch),
          icon: const Icon(Icons.route_rounded),
          label: Text(RouteS.plan),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.text,
    this.trailing,
    this.color,
    this.ink,
    required this.onTap,
    this.onLongPress,
    this.onRemove,
  });

  final Widget icon;
  final String title;
  final String? text;
  final String? trailing;
  final Color? color;
  final Color? ink;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Shows a cross at the end.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Material(
        color: color ?? context.colors.sunken,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 12, onRemove == null ? 14 : 2, 12),
            child: Row(
              children: [
                IconTheme.merge(
                  data: IconThemeData(color: ink),
                  child: icon,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.titleMedium!.copyWith(color: ink)),
                      if (text != null) Text(text!, style: theme.bodySmall),
                    ],
                  ),
                ),
                if (trailing != null) Text(trailing!, style: theme.titleMedium),
                if (onRemove != null)
                  IconButton(
                    onPressed: onRemove,
                    tooltip: RouteS.remove,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
