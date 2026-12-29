import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../format.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'route_lines.dart';
import 'route_map.dart';
import 'route_mark.dart';
import 'route_strings.dart';
import 'route_tools.dart';
import 'route_watch.dart';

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

class _BackPageState extends State<BackPage> {
  final _map = SkiMapController();
  late final Timer _clock;
  CatchUp? _found;
  bool _searched = false;
  bool _touched = false;
  List<TrackLine> _lines = const [];

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 25), (_) => _find());
    WidgetsBinding.instance.addPostFrameCallback((_) => _find());
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<void> _find() async {
    if (!mounted) return;
    final watch = widget.watch, services = context.services;
    final live = services.recorder.live.value;
    final track = watch.track, at = live.last?.geo;
    if (track == null || at == null) return setState(() => _searched = true);
    final tools = await RouteTools.of(services);
    if (!mounted) return;
    final riding = RouteTools.ridingNow(live, services.mapData);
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
      final way = [for (final leg in found?.way.legs ?? const <RouteLeg>[]) ...leg.line];
      _lines = way.isEmpty ? const [] : [routeLine(way)];
    });
    if (!_touched) _fit();
  }

  void _fit() {
    final me = context.services.recorder.live.value.last?.geo;
    final points = [?me, ?_found?.place, for (final line in _lines) ...line.points];
    if (points.isNotEmpty) _map.fit(points, padding: _padding);
  }

  static const _padding = EdgeInsets.fromLTRB(44, 52, 44, 44);

  String _placeOf(CatchUp to) {
    final steps = widget.watch.track!.plan.steps;
    final step = steps[to.step];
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(backTitle(widget.watch))),
    body: Column(
      children: [
        Expanded(
          child: RouteMap(
            watch: widget.watch,
            controller: _map,
            initialFit: [
              context.services.recorder.live.value.last?.geo ?? widget.watch.route!.stops.first.geo,
              widget.watch.route!.stops.first.geo,
            ],
            padding: _padding,
            lines: _lines,
            pin: _found?.place,
            pinLabel: _found == null ? '' : _placeOf(_found!),
            onPanned: () => _touched = true,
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
                child: SizedBox(width: double.infinity, child: _content(context)),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final found = _found, fmt = context.fmt;
    if (found == null) {
      return Text(
        !_searched
            ? RouteS.loading
            : context.services.recorder.live.value.last == null
            ? S.noPosition
            : RouteS.noWayBack,
        style: text.titleMedium,
      );
    }
    final hard = found.way.aboveLimitM.entries.firstOrNull;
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
            _Arrival(S.you, fmt.time(found.arrival)),
            if (found.groupArrival case final at?) _Arrival(RouteS.theGroup, fmt.time(at)),
          ],
        ),
        if (hard != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: HardNote(difficulty: hard.key, metres: hard.value),
          ),
        const SizedBox(height: 8),
        for (final leg in found.way.legs)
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
                Text(fmt.minutes(Duration(seconds: leg.seconds.round())), style: text.titleSmall),
              ],
            ),
          ),
      ],
    );
  }
}

class _Arrival extends StatelessWidget {
  const _Arrival(this.who, this.time);

  final String who;
  final String time;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(who, style: Theme.of(context).textTheme.bodySmall),
      Text(time, style: SkiText.digits(28, color: context.colors.ink)),
    ],
  );
}
