import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../together/tell_errors.dart';
import 'route_people.dart';
import 'route_strings.dart';
import 'route_watch.dart';

/// Whether I may set the group's route.
bool maySetRoute(BuildContext context) => context.services.group.view.value.me?.admin ?? false;

/// Says that a change of the group's route is only on my map: with the way to
/// give it to the others, or else the way back to theirs.
void tellChangedMine(BuildContext context, RouteWatch watch, {required VoidCallback undo}) =>
    maySetRoute(context)
    ? showMessage(
        context,
        RouteS.changedMine,
        action: SnackBarAction(
          label: RouteS.shareChanged,
          onPressed: () => shareChanged(context, watch),
        ),
      )
    : showMessage(context, RouteS.changedMine, undo: undo);

/// Makes my route the one of the group, with the same name and start, for the same people.
Future<void> shareChanged(BuildContext context, RouteWatch watch) async {
  final AppServices(:group, :routes) = context.services;
  final route = watch.route;
  if (route == null || !watch.isOwn) return;
  final people = watch.people;
  final done = await tellErrors(
    context,
    () => group.setRoute(route.name, route.stops, startAt: route.startAt, people: people),
  );
  if (!done) return;
  if (context.mounted) showMessage(context, sharedText(group.view.value, people));
  // Unless a tap has made another one meanwhile.
  if (identical(routes.book.value.following, route)) {
    await routes.update(routes.book.value.follow(null));
  }
}
