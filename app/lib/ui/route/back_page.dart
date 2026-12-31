import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/screen_clock.dart';
import '../format.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/late_lifts.dart';
import '../together/my_place.dart';
import 'route_lines.dart';
import 'route_mark.dart';
import 'route_strings.dart';
import 'route_tools.dart';
import 'route_watch.dart';
import 'way_view.dart';

String backTitle(RouteWatch watch) => watch.group == null ? RouteS.backToRoute : RouteS.backToGroup;

/// For somebody who has lost the others: where to catch them, and the way there.
class BackPage extends StatefulWidget {
  const BackPage({super.key, required this.watch});

  final RouteWatch watch;

  static Future<void> open(BuildContext context, RouteWatch watch) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => BackPage(watch: watch)));

  @override
  State<BackPage> createState() => _BackPageState();
}

class _BackPageState extends State<BackPage> with ScreenClock, MyPlace {
  final _map = SkiMapController();
  CatchUp? _found;
  bool _needsLift = false;
  bool _searched = false;
  bool _touched = false;
  List<TrackLine> _lines = const [];

  @override
  Duration get every => const Duration(seconds: 25);

  @override
  GeoPoint? get me => context.services.recorder.live.value.last?.geo;

  @override
  void askAgain() => unawaited(onClock());

  @override
  Future<void> onClock() async {
    lookIfOld();
    if (mapComing) return;
    final watch = widget.watch, services = context.services;
    final live = services.recorder.live.value;
    final track = watch.track, at = myPlace;
    if (track == null || at == null) return setState(() => _searched = true);
    final tools = await RouteTools.of(services);
    if (!mounted) return;
    // Not any more, if the phone has found me somewhere since.
    final riding = foundAt != null ? null : RouteTools.ridingNow(live, services.mapData);
    final reach = tools.router.reachFrom(
      at,
      RouteTools.skierOf(services),
      onLiftId: riding?.lift.id,
      down: riding?.down ?? false,
    );
    final found = catchUp(
      track,
      reach,
      uiNow(),
      group: watch.groupForecast,
      fromM: watch.mine?.metres ?? 0,
    );
    setState(() {
      _searched = true;
      _found = found;
      _needsLift = found?.way.needsLift(onLiftId: riding?.lift.id) ?? false;
      final way = [for (final leg in found?.way.legs ?? const <RouteLeg>[]) ...leg.line];
      _lines = way.isEmpty ? const [] : [routeLine(way)];
    });
    if (!_touched) _fit();
  }

  void _fit() {
    final points = [?myPlace, ?_found?.place, for (final line in _lines) ...line.points];
    if (points.isNotEmpty) _map.fit(points, padding: WayView.padding);
  }

  String _placeOf(CatchUp to) {
    final steps = widget.watch.track!.plan.steps;
    final step = steps[to.step];
    if (step.isPlace) {
      final last = step.way.map((part) => part.piste).nonNulls.lastOrNull;
      return step.label.isNotEmpty
          ? step.title
          : last == null
          ? RouteS.theEnd
          : RouteS.onPiste(pisteTitle(last));
    }
    final piste = step.piste;
    if (piste == null) {
      final lift = liftTitle(step.lift!);
      return to.atEnd != step.down ? S.liftTop(lift) : S.liftBottom(lift);
    }
    final next = steps.elementAtOrNull(to.step + 1);
    final amid = to.atEnd
        ? next?.goesOnFrom(step) ?? false
        : to.step > 0 && step.goesOnFrom(steps[to.step - 1]);
    if (amid) return RouteS.onPiste(pisteTitle(piste));
    if (!to.atEnd) return RouteS.pisteStart(pisteTitle(piste));
    // A lift is easier to find than the end of a piste.
    return next?.lift != null && next!.filledIn.isEmpty && !next.down
        ? S.liftBottom(liftTitle(next.lift!))
        : RouteS.pisteEnd(pisteTitle(piste));
  }

  @override
  Widget build(BuildContext context) => WayView(
    title: backTitle(widget.watch),
    watch: widget.watch,
    controller: _map,
    initialFit: [
      context.services.recorder.live.value.last?.geo ?? widget.watch.route!.stops.first.geo,
      widget.watch.route!.stops.first.geo,
    ],
    lines: _lines,
    pin: _found?.place,
    pinLabel: _found == null ? '' : _placeOf(_found!),
    onPanned: () => _touched = true,
    child: _content(context),
  );

  Widget _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final found = _found, fmt = context.fmt;
    if (found == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            !_searched
                ? RouteS.loading
                : myPlace == null
                ? S.noPosition
                : RouteS.noWayBack,
            style: text.titleMedium,
          ),
          myAge(context),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          found.groupArrival == null ? RouteS.goOnFrom : RouteS.catchThem,
          style: text.bodyMedium!.copyWith(color: context.colors.soft),
        ),
        Text(_placeOf(found), style: text.titleLarge),
        const SizedBox(height: 12),
        Row(
          spacing: 32,
          children: [
            WayNumber(S.you, fmt.time(found.arrival)),
            if (found.groupArrival case final at?) WayNumber(RouteS.theGroup, fmt.time(at)),
          ],
        ),
        myAge(context),
        if (_needsLift) const LateLifts.mine(),
        WayLegs(way: found.way),
      ],
    );
  }
}
