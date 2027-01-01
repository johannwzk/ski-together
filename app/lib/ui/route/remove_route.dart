import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../together/tell_errors.dart';
import 'route_people.dart';
import 'route_strings.dart';
import 'route_watch.dart';
import 'share_route.dart';

/// Whether everybody loses the route when I remove it.
bool _forEverybody(BuildContext context, RouteWatch watch) => !watch.isOwn && maySetRoute(context);

/// Takes the route off the map at once, with a way back. Whoever could also take
/// it from everybody is asked which one it is. False when it stays.
Future<bool> removeRoute(BuildContext context, RouteWatch watch) async {
  if (_forEverybody(context, watch)) return askToRemoveRoute(context, watch);
  await _removeMine(context, watch);
  return true;
}

/// At the end of the route, which nobody needs any more. The others keep the group's until they
/// are there as well.
Future<void> routeArrived(BuildContext context, RouteWatch watch) =>
    _removeMine(context, watch, message: RouteS.done);

Future<void> _removeMine(BuildContext context, RouteWatch watch, {String? message}) async {
  final route = watch.route;
  if (route == null) return;
  final routes = context.services.routes;
  final before = routes.book.value, own = watch.isOwn;
  // First, as whatever was tapped goes away with the route.
  showMessage(
    context,
    message ?? (own ? RouteS.removed : RouteS.removedMine),
    undo: () => routes.update(before),
  );
  await routes.update(own ? before.follow(null) : before.hide(route));
}

/// After a long press, which happens by accident with gloves on.
Future<bool> askToRemoveRoute(BuildContext context, RouteWatch watch) async {
  final route = watch.route;
  if (route == null) return false;
  final everybody = _forEverybody(context, watch);
  final view = context.services.group.view.value;
  final choice = await showSkiSheet<_Choice>(context, (context) {
    final red = Theme.of(context).colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          route.name,
          text: switch (route.people) {
            _ when !everybody => null,
            null => RouteS.everybodyHasIt,
            final people => sharedWith(view, people),
          },
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, _Choice.mine),
          icon: const Icon(Icons.close_rounded),
          label: Text(watch.isOwn ? RouteS.remove : RouteS.removeMine),
        ),
        if (everybody) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, _Choice.everybody),
            style: OutlinedButton.styleFrom(
              foregroundColor: red,
              side: BorderSide(color: red, width: 1.5),
            ),
            child: Text(RouteS.removeForAll),
          ),
        ],
      ],
    );
  });
  if (choice == null || !context.mounted) return false;
  if (choice == _Choice.everybody) return tellErrors(context, context.services.group.clearRoute);
  await _removeMine(context, watch);
  return true;
}

enum _Choice { mine, everybody }
