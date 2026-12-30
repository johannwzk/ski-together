import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/screen_clock.dart';
import '../format.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import '../together/late_lifts.dart';
import 'route_lines.dart';
import 'route_strings.dart';
import 'route_tools.dart';
import 'route_watch.dart';
import 'way_view.dart';

/// Where somebody wants to go.
class WayGoal {
  WayGoal.place(SkiPlace place)
    : name = placeTitle(place),
      pinLabel = placeTitle(place),
      places = [place.point];

  WayGoal.lift(Lift lift)
    : name = liftTitle(lift),
      pinLabel = S.liftBottom(liftTitle(lift)),
      places = [lift.bottom];

  /// To the start of [sections], which are one piste called [name].
  WayGoal.piste(this.name, List<Piste> sections)
    : pinLabel = RouteS.pisteStart(name),
      places = _starts(sections);

  final String name;
  final String pinLabel;

  /// The way goes to the nearest of these.
  final List<GeoPoint> places;

  /// Beginnings that no other section leads to.
  static List<GeoPoint> _starts(List<Piste> sections) {
    final all = [for (final s in sections) s.isArea ? _highest(s.line) : s.line.first];
    final heads = [
      for (final (i, start) in all.indexed)
        if (!sections.indexed.any(
          (o) => o.$1 != i && !o.$2.isArea && distanceM(o.$2.line.last, start) < 40,
        ))
          start,
    ];
    return heads.isEmpty ? all : heads;
  }

  static GeoPoint _highest(List<GeoPoint> line) =>
      line.reduce((a, b) => (b.ele ?? 0) > (a.ele ?? 0) ? b : a);
}

/// The way from here to a hut, lift or piste. It follows who is on the way.
class WayPage extends StatefulWidget {
  const WayPage({super.key, required this.goal, required this.watch});

  final WayGoal goal;
  final RouteWatch watch;

  static Future<void> open(BuildContext context, RouteWatch watch, WayGoal goal) async {
    final navigator = Navigator.of(context);
    await askHardestPiste(context);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => WayPage(goal: goal, watch: watch),
      ),
    );
  }

  @override
  State<WayPage> createState() => _WayPageState();
}

enum _Search { running, noPosition, noWay, found }

class _WayPageState extends State<WayPage> with ScreenClock {
  final _map = SkiMapController();
  int _triesWithoutPosition = 0;
  var _search = _Search.running;
  bool _touched = false;
  GeoPoint? _me;
  late GeoPoint _pin = widget.goal.places.first;
  SkiRoute? _way;
  OutOfReach? _whyNot;
  bool _needsLift = false;
  DateTime _foundAt = uiNow();
  List<TrackLine> _lines = const [];

  /// The map itself needs a moment before it knows the position.
  @override
  Duration get every => Duration(seconds: _me == null ? 2 : 25);

  @override
  Future<void> onClock() async {
    final services = context.services;
    final live = services.recorder.live.value;
    final at = live.last?.geo ?? await _map.myLocation();
    if (!mounted) return;
    if (at == null) {
      if (++_triesWithoutPosition > 3) setState(() => _search = _Search.noPosition);
      return;
    }
    if (_me == null) {
      _me = at;
      restartClock();
    }
    final tools = await RouteTools.of(services);
    if (!mounted) return;
    final riding = RouteTools.ridingNow(live, services.mapData);
    final reach = tools.router.reachFrom(
      at,
      RouteTools.skierOf(services),
      onLiftId: riding?.lift.id,
      down: riding?.down ?? false,
    );
    var least = double.infinity;
    GeoPoint? nearest;
    for (final place in widget.goal.places) {
      final seconds = reach.secondsTo(place) ?? double.infinity;
      if (seconds < least) (nearest, least) = (place, seconds);
    }
    final way = nearest == null ? null : reach.routeTo(nearest);
    setState(() {
      _me = at;
      _pin = nearest ?? _pin;
      _way = way;
      _whyNot = way == null ? reach.outOfReach(_pin) : null;
      _needsLift = way?.needsLift(onLiftId: riding?.lift.id) ?? false;
      _foundAt = uiNow();
      _search = way == null ? _Search.noWay : _Search.found;
      final line = [for (final leg in way?.legs ?? const <RouteLeg>[]) ...leg.line];
      _lines = line.isEmpty ? const [] : [routeLine(line)];
    });
    if (!_touched) {
      _map.fit([at, _pin, for (final line in _lines) ...line.points], padding: WayView.padding);
    }
  }

  @override
  Widget build(BuildContext context) => WayView(
    title: widget.goal.name,
    watch: widget.watch,
    controller: _map,
    initialFit: [?(_me ?? context.services.recorder.live.value.last?.geo), ...widget.goal.places],
    lines: _lines,
    pin: _pin,
    pinLabel: widget.goal.pinLabel,
    onPanned: () => _touched = true,
    child: _content(context),
  );

  Widget _content(BuildContext context) {
    final text = Theme.of(context).textTheme, fmt = context.fmt;
    final way = _way;
    final seconds = way?.seconds.round() ?? 0;
    final message = switch (_search) {
      _Search.running => RouteS.loading,
      _Search.noPosition => S.noPosition,
      _Search.noWay => S.noWay(_whyNot!),
      _Search.found => seconds < 45 ? S.placeHere : null,
    };
    if (message != null) return Text(message, style: text.titleMedium);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 32,
          children: [
            WayNumber(RouteS.arrival, fmt.time(_foundAt.add(Duration(seconds: seconds)))),
            WayNumber(RouteS.onTheWay, fmt.minutes(Duration(seconds: seconds))),
          ],
        ),
        if (_needsLift) const LateLifts.mine(),
        WayLegs(way: way!),
      ],
    );
  }
}
