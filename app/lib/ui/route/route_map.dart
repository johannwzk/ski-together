import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/screen_clock.dart';
import '../map/map_people.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/people_watch.dart';
import 'route_watch.dart';

/// The map of the route pages.
class RouteMap extends StatefulWidget {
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
    this.highlight,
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
  final List<GeoPoint>? highlight;
  final VoidCallback? onPanned;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> with ScreenClock {
  PeopleWatch? _people;

  @override
  Duration get every => const Duration(seconds: 15);

  @override
  void onScreen() => _people?.awake = isOnScreen;

  @override
  void onClock() => _people?.refresh();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.friends) {
      _people ??= PeopleWatch(context.services, widget.controller)..awake = isOnScreen;
    }
  }

  @override
  void dispose() {
    _people?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final RouteMap(:watch, :controller, :creditsBottom) = widget;
    final services = context.services;
    final demo = Services.of(context).demo;
    return Stack(
      children: [
        Positioned.fill(
          child: ListenableBuilder(
            listenable: Listenable.merge([services.mapData.view, services.recorder.live]),
            builder: (context, _) => SkiMapView(
              controller: controller,
              initialFit: widget.initialFit,
              people: _people ?? const AlwaysStoppedAnimation(MapPeople.nobody),
              padding: widget.padding,
              nativeLocation: !demo && watch.issues.locationAllowed,
              onPanned: widget.onPanned,
              onMoved: services.mapData.ensureAround,
              scene: MapScene(
                skiMap: context.shownMap(services.mapData.view.value.map),
                hardest: context.hardestShown,
                track: widget.lines,
                me: demo ? services.recorder.live.value.last?.geo : null,
                meColor: context.settings.color,
                meet: widget.pin,
                meetLabel: widget.pinLabel,
                highlight: [?widget.highlight],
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
