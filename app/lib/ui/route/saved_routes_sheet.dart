import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/meet_title.dart';
import 'route_strings.dart';

/// The routes kept on this phone. Gives back the one that was tapped.
class SavedRoutesSheet extends StatelessWidget {
  const SavedRoutesSheet({super.key});

  Future<void> _delete(BuildContext context, SharedRoute route) async {
    final routes = context.services.routes;
    final sure = await confirm(
      context,
      title: RouteS.deleteTitle,
      text: route.name,
      action: S.delete,
      keep: RouteS.deleteKeep,
      dangerous: true,
    );
    if (!sure) return;
    final book = routes.book.value;
    await routes.update(book.keep([...book.saved]..remove(route)));
  }

  @override
  Widget build(BuildContext context) {
    final map = context.services.mapData.view.value.map;
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: context.services.routes.book,
      builder: (context, book, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          SheetHeader(RouteS.savedRoutes),
          for (final route in book.saved)
            Material(
              color: context.colors.sunken,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.pop(context, route),
                onLongPress: () => _delete(context, route),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(route.name, style: text.titleMedium),
                            Text(
                              _content(route, map),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: S.delete,
                        onPressed: () => _delete(context, route),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _content(SharedRoute route, SkiMap map) {
    final titles = <String>{};
    for (final RouteStop(:featureId, :label) in route.stops.skip(1)) {
      if (map.liftById[featureId] case final lift?) {
        titles.add(liftTitle(lift));
      } else if (map.pisteById[featureId] case final piste?) {
        titles.add(pisteTitle(piste));
      } else if (featureId == null) {
        titles.add(label.isEmpty ? S.spot : meetTitle(label));
      }
    }
    return titles.isEmpty ? RouteS.unknown : titles.join(', ');
  }
}
