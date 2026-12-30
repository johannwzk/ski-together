import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'route_picker.dart';
import 'route_strings.dart';
import 'route_watch.dart';

/// Above the map while taps on it make a route: what the next one is for, and
/// the way out.
class PickBand extends StatelessWidget {
  const PickBand({super.key});

  Future<void> _undo(BuildContext context, RoutePicker picker) async {
    final problem = await picker.undo();
    if (problem != null && context.mounted) showMessage(context, problem);
  }

  @override
  Widget build(BuildContext context) {
    final watch = RouteScope.of(context);
    final picker = watch.picker;
    return ListenableBuilder(
      listenable: picker,
      builder: (context, _) {
        final picking = picker.picking;
        if (picking == null) return const SizedBox();
        const ink = SkiColors.onGo;
        final text = Theme.of(context).textTheme;
        final note = picking == Picking.stop ? _endOf(context, watch) : picker.waiting?.name;
        // Otherwise a screen reader takes it for as large as the page.
        return Semantics(
          container: true,
          liveRegion: true,
          child: Material(
            color: SkiColors.go,
            child: IconTheme.merge(
              data: const IconThemeData(color: ink),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.touch_app_rounded, size: 30),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(switch (picking) {
                            Picking.start => RouteS.tapStart,
                            Picking.goal => RouteS.tapGoal,
                            Picking.stop => RouteS.tapNext,
                          }, style: text.titleMedium!.copyWith(color: ink)),
                          if (note != null)
                            Text(
                              note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyMedium!.copyWith(color: ink),
                            ),
                        ],
                      ),
                    ),
                    if (picker.canUndo)
                      IconButton(
                        onPressed: () => _undo(context, picker),
                        tooltip: S.undo,
                        color: ink,
                        icon: const Icon(Icons.undo_rounded, size: 28),
                      ),
                    if (picking == Picking.stop)
                      TextButton(
                        onPressed: picker.done,
                        style: TextButton.styleFrom(foregroundColor: ink),
                        child: Text(S.done),
                      )
                    else
                      IconButton(
                        onPressed: picker.done,
                        tooltip: S.cancel,
                        color: ink,
                        icon: const Icon(Icons.close_rounded, size: 28),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Where the route ends now, and when.
  String? _endOf(BuildContext context, RouteWatch watch) {
    final forecast = watch.forecast;
    return forecast == null
        ? null
        : RouteS.until(watch.rows.last.title, context.fmt.time(forecast.end));
  }
}
