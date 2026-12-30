import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';
import '../map/map_tag.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/friend_status.dart';
import 'route_watch.dart';

/// The map of the route pages.
class RouteMap extends StatelessWidget {
  const RouteMap({
    super.key,
    required this.watch,
    required this.controller,
    required this.initialFit,
    required this.lines,
    this.padding = const EdgeInsets.all(40),
    this.creditsBottom = 0,
    this.friends = true,
    this.pin,
    this.pinLabel = '',
    this.tags = const [],
    this.highlight,
    this.onTapAt,
    this.onPanned,
  });

  final RouteWatch watch;
  final SkiMapController controller;
  final List<GeoPoint> initialFit;
  final List<TrackLine> lines;
  final EdgeInsets padding;

  /// What covers the map from below, so that its credits stay readable.
  final double creditsBottom;
  final bool friends;
  final GeoPoint? pin;
  final String pinLabel;
  final List<MapTag> tags;
  final List<GeoPoint>? highlight;
  final void Function(GeoPoint at, double reachM)? onTapAt;
  final VoidCallback? onPanned;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final demo = Services.of(context).demo;
    return Stack(
      children: [
        Positioned.fill(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              services.mapData.view,
              services.group.view,
              services.recorder.live,
            ]),
            builder: (context, _) => SkiMapView(
              controller: controller,
              initialFit: initialFit,
              padding: padding,
              nativeLocation: !demo && watch.issues.locationAllowed,
              onTapAt: onTapAt,
              onPanned: onPanned,
              onMoved: services.mapData.ensureAround,
              scene: MapScene(
                skiMap: context.shownMap(services.mapData.view.value.map),
                hardest: context.hardestShown,
                track: lines,
                people: [
                  if (friends)
                    for (final m in services.group.view.value.others)
                      if (m.position case final p?)
                        MapPerson(
                          id: m.id,
                          name: m.name,
                          color: m.color,
                          at: p.geo,
                          old: isOld(p),
                          note: isOld(p) ? context.fmt.ago(p.time) : null,
                        ),
                ],
                me: demo ? services.recorder.live.value.last?.geo : null,
                meColor: context.settings.color,
                meet: pin,
                meetLabel: pinLabel,
                tags: tags,
                highlight: [?highlight],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          bottom: creditsBottom,
          child: Container(
            color: context.colors.surface,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              S.attribution,
              style: Theme.of(context).textTheme.labelSmall!.copyWith(fontSize: 11),
            ),
          ),
        ),
      ],
    );
  }
}
