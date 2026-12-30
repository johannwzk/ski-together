import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'route_map.dart';
import 'route_mark.dart';
import 'route_strings.dart';
import 'route_watch.dart';

/// A page with one way on the map, and below it [child] with what to know about it.
class WayView extends StatelessWidget {
  const WayView({
    super.key,
    required this.title,
    required this.watch,
    required this.controller,
    required this.initialFit,
    required this.lines,
    required this.pin,
    required this.pinLabel,
    required this.onPanned,
    required this.child,
  });

  /// Room around the way, for the pin and names.
  static const padding = EdgeInsets.fromLTRB(44, 52, 44, 44);

  final String title;
  final RouteWatch watch;
  final SkiMapController controller;
  final List<GeoPoint> initialFit;
  final List<TrackLine> lines;
  final GeoPoint? pin;
  final String pinLabel;
  final VoidCallback onPanned;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Column(
      children: [
        Expanded(
          child: RouteMap(
            watch: watch,
            controller: controller,
            initialFit: initialFit,
            padding: padding,
            lines: lines,
            pin: pin,
            pinLabel: pinLabel,
            onPanned: onPanned,
          ),
        ),
        Material(
          color: context.colors.surface,
          elevation: 8,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: SizedBox(width: double.infinity, child: child),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The lifts and pistes of a way in order, and whether it is harder than liked.
class WayLegs extends StatelessWidget {
  const WayLegs({super.key, required this.way});

  final SkiRoute way;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hard = way.aboveLimitM.entries.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hard != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: HardNote(
              difficulty: hard.key,
              metres: hard.value,
              ungroomed: way.skiRoutesUngroomed,
            ),
          ),
        const SizedBox(height: 8),
        for (final leg in way.legs)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              spacing: 14,
              children: [
                leg.lift == null && leg.piste == null
                    ? const SizedBox.square(
                        dimension: 40,
                        child: Icon(Icons.directions_walk_rounded),
                      )
                    : RouteMark(piste: leg.piste),
                Expanded(
                  child: Text(
                    leg.lift == null && leg.piste == null
                        ? RouteS.walk
                        : stepTitle(lift: leg.lift, piste: leg.piste),
                    style: text.titleMedium,
                  ),
                ),
                Text(
                  context.fmt.minutes(Duration(seconds: leg.seconds.round())),
                  style: text.titleSmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A large number with what it is above it.
class WayNumber extends StatelessWidget {
  const WayNumber(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      Text(value, style: SkiText.digits(28, color: context.colors.ink)),
    ],
  );
}
