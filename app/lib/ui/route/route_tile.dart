import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../settings/hardest_piste.dart';
import '../theme/colors.dart';
import 'back_page.dart';
import 'remove_route.dart';
import 'route_mark.dart';
import 'route_page.dart';
import 'route_strings.dart';
import 'route_warnings.dart';
import 'route_watch.dart';
import 'saved_routes_sheet.dart';
import 'share_route.dart';

/// The route of the day in the panel: what comes next, and when. Nothing
/// without a route.
class RouteTile extends StatelessWidget {
  const RouteTile({super.key});

  @override
  Widget build(BuildContext context) {
    final watch = RouteScope.of(context);
    if (watch.route == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Strip(watch: watch),
        if (watch.covered != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: _GroupsRoute(watch: watch),
          ),
      ],
    );
  }
}

/// Below an own route that has taken the place of the group's: the way to have
/// the same one as the others again.
class _GroupsRoute extends StatelessWidget {
  const _GroupsRoute({required this.watch});

  final RouteWatch watch;

  @override
  Widget build(BuildContext context) {
    final routes = context.services.routes;
    return maySetRoute(context)
        ? BusyButton(
            label: watch.people == null ? RouteS.share : RouteS.shareChanged,
            quiet: true,
            onPressed: () => shareChanged(context, watch),
          )
        : OutlinedButton(
            onPressed: () => routes.update(routes.book.value.follow(null)),
            child: FittedBox(child: Text(RouteS.showGroups)),
          );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.watch});

  final RouteWatch watch;

  @override
  Widget build(BuildContext context) {
    final route = watch.route!;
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
    final rows = watch.rows;
    final begun = forecast.metres > 0;
    final next = begun ? watch.rowAt(forecast.metres) + 1 : 0;
    final isLast = next == rows.length;
    final row = isLast ? rows.last : rows[next];
    return Column(
      children: [
        _Tile(
          icon: RouteMark.row(row, size: 36),
          title: isLast
              ? RouteS.last(row.title)
              : begun
              ? RouteS.next(row.title)
              : row.isPlace
              ? row.title
              : RouteS.first(row.title),
          text: RouteS.until(route.name, fmt.time(forecast.end)),
          trailing: isLast ? null : fmt.time(forecast.timeAt(row.timeM)),
          onTap: open,
          onRemove: remove,
          onLongPress: ask,
        ),
        if (!begun)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: RouteWarnings(watch.track!.plan),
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

/// Begins a route on the map, brings back a saved one, or the group's after it
/// was taken off the map.
class PlanRouteButton extends StatelessWidget {
  const PlanRouteButton({super.key});

  Future<void> _plan(BuildContext context, RouteWatch watch) async {
    await askHardestPiste(context);
    await watch.picker.plan();
  }

  Future<void> _openSaved(BuildContext context) async {
    final routes = context.services.routes;
    final myId = context.services.group.view.value.myId;
    final route = await showSkiSheet<SharedRoute>(context, (_) => const SavedRoutesSheet());
    if (route == null) return;
    await routes.update(
      routes.book.value.follow(
        SharedRoute(name: route.name, stops: route.stops, byMemberId: myId ?? '', setAt: uiNow()),
      ),
    );
  }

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
          onPressed: () => _plan(context, watch),
          icon: const Icon(Icons.route_rounded),
          label: Text(RouteS.plan),
        ),
        ValueListenableBuilder(
          valueListenable: routes.book,
          builder: (context, book, _) => book.saved.isEmpty
              ? const SizedBox.shrink()
              : OutlinedButton.icon(
                  onPressed: () => _openSaved(context),
                  icon: const Icon(Icons.bookmark_outline_rounded),
                  label: Text(RouteS.savedRoutes),
                ),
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
