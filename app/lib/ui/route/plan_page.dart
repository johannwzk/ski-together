import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/height_reporter.dart';
import '../common/sheets.dart';
import '../map/map_camera.dart';
import '../map/map_scene.dart';
import '../map/map_tag.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../together/map_buttons.dart';
import 'option_tags.dart';
import 'plan_panel.dart';
import 'route_lines.dart';
import 'route_map.dart';
import 'route_mark.dart';
import 'route_strings.dart';
import 'route_tools.dart';
import 'route_watch.dart';
import 'save_route_sheet.dart';
import 'saved_routes_sheet.dart';

/// Puts a route together on the map: tap where to start, then what comes next.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.watch, this.change});

  final RouteWatch watch;

  /// A route to go on with. Without it, the plan left unfinished last time.
  final SharedRoute? change;

  static Future<void> open(BuildContext context, RouteWatch watch, {SharedRoute? change}) async {
    final navigator = Navigator.of(context);
    await askHardestPiste(context);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => PlanPage(watch: watch, change: change),
      ),
    );
  }

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  final _map = SkiMapController();
  late final AppServices _services;
  late final List<GeoPoint> _initialFit;
  RouteTools? _tools;
  bool _ready = false;

  RoutePlan? _plan;
  List<RouteOption> _options = const [];
  List<TrackLine> _lines = const [];
  bool? _dark;

  /// Names and times on the lines, by lift or piste.
  Map<String, MapTag> _tags = const {};
  MapCamera? _camera;

  /// The stops to continue with as soon as the map is there.
  List<RouteStop>? _pending;
  String? _name;

  double _barHeight = 90;
  double _panelHeight = 220;

  /// Moved by hand since the last choice: then the map stays.
  bool _touched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dark != context.isDark) {
      _dark = context.isDark;
      _draw();
      _tag();
    }
    if (_ready) return;
    _ready = true;
    _services = context.services;
    _name = widget.change?.name;
    _pending = widget.change?.stops ?? widget.watch.draft;
    _initialFit = _area();
    _services.mapData.view.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    if (_ready) _services.mapData.view.removeListener(_load);
    super.dispose();
  }

  /// The lifts of the ski area I am in, or of the first one on the map.
  List<GeoPoint> _area() {
    final lifts = _services.mapData.view.value.map.lifts;
    if (lifts.isEmpty) return const [GeoPoint(45.7, 6.5), GeoPoint(47.8, 13.6)];
    final me = _services.recorder.live.value.last?.geo;
    final near = me == null
        ? lifts.first
        : lifts.reduce((a, b) => distanceM(me, a.bottom) <= distanceM(me, b.bottom) ? a : b);
    final area = near.areaIds.firstOrNull;
    return [
      for (final l in lifts)
        if (area == null ? distanceM(near.bottom, l.bottom) < 5000 : l.areaIds.contains(area)) ...[
          l.bottom,
          l.top,
        ],
    ];
  }

  /// Runs again whenever the map has grown, for example after moving it.
  Future<void> _load() async {
    final map = _services.mapData.view.value.map;
    if (map.isEmpty) return;
    final tools = await RouteTools.of(_services);
    if (!mounted || identical(tools, _tools) || !identical(map, _services.mapData.view.value.map)) {
      return;
    }
    final first = _tools == null;
    _tools = tools;
    final plan = _plan;
    if (_pending case final stops?) {
      _pending = null;
      _set(tools.planner.fromStops(stops));
    } else if (plan != null) {
      // A plan belongs to the map it was made on.
      final again = plan.steps.isEmpty
          ? tools.planner.begin(plan.start)
          : tools.planner.fromStops(plan.toStops(startLabel: RouteS.start));
      _set(again ?? plan, fit: false);
    } else if (first) {
      setState(() {});
    }
  }

  void _set(RoutePlan? plan, {bool fit = true}) {
    setState(() {
      _plan = plan;
      _options = plan == null ? const [] : _tools!.planner.options(plan);
      _draw();
      _tag();
    });
    widget.watch.draft = widget.change != null || plan == null || plan.steps.isEmpty
        ? null
        : plan.toStops(startLabel: RouteS.start);
    if (!fit) return;
    _touched = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  void _draw() {
    final plan = _plan;
    _lines = plan == null ? const [] : planLines(plan, _options, dark: _dark!);
  }

  /// Shows where one is now and everything that can follow.
  void _fit() {
    final plan = _plan;
    if (!mounted || _touched) return;
    if (plan == null) return _map.fit(_initialFit, padding: _padding);
    final offered = [
      for (final o in _options)
        if (!o.down) ...o.line,
    ];
    final here = plan.steps.lastOrNull?.end ?? plan.start.place;
    final shown = [
      here,
      ...offered,
      if (offered.isEmpty)
        for (final part in plan.parts) ...part.line,
    ];
    _map.fit(shown, padding: _padding);
    setState(() {
      _camera = MapCamera.fit(shown, MediaQuery.sizeOf(context), padding: _padding);
      _tag();
    });
  }

  /// The tags fit the map as it was last shown, not as it was moved by hand.
  void _tag() {
    final plan = _plan, camera = _camera;
    if (plan == null || camera == null) {
      _tags = const {};
      return;
    }
    final size = MediaQuery.sizeOf(context);
    _tags = placeTags(
      _options,
      camera: camera,
      size: size,
      free: Rect.fromLTRB(6, _barHeight + 6, size.width - 6, size.height - _panelHeight - 26),
      pin: plan.steps.isEmpty ? plan.start.place : null,
      tagOf: (option, at) {
        final seconds = optionSeconds(_tools!.planner, plan, option, _services.sessions.pace);
        return MapTag(
          at: at,
          title: option.piste?.ref ?? stepTitle(lift: option.lift, piste: option.piste),
          note: seconds == null ? '' : context.fmt.minutes(Duration(seconds: seconds.round())),
          color: optionColor(option, dark: _dark!),
        );
      },
    );
  }

  EdgeInsets get _padding => EdgeInsets.fromLTRB(36, _barHeight + 28, 36, _panelHeight + 36);

  void _onTapAt(GeoPoint at, double reachM) {
    final planner = _tools?.planner, plan = _plan;
    if (planner == null) return;
    if (plan == null) {
      final start = planner.startNear(at, maxM: math.max(60, reachM * 1.5)) ?? _liftAt(at, reachM);
      return start == null ? showMessage(context, RouteS.nothingHere) : _begin(start);
    }
    final tag = _tagAt(at, reachM);
    if (tag != null) return _add(tag);
    final id = _featureAt(at, reachM);
    if (id == null) return showMessage(context, RouteS.nothingHere);
    _add(id, near: at);
  }

  RouteStart? _liftAt(GeoPoint at, double reachM) {
    for (final lift in _tools!.map.lifts) {
      if ((projectOnLine(at, lift.line)?.distanceM ?? reachM) < reachM) {
        return RouteStart(lift.bottom, lift: lift);
      }
    }
    return null;
  }

  String? _tagAt(GeoPoint at, double reachM) {
    final metersPerPixel = reachM / fingerPx;
    for (final MapEntry(key: id, value: tag) in _tags.entries) {
      final across = distanceM(GeoPoint(tag.at.lat, at.lon), tag.at);
      final up = distanceM(GeoPoint(at.lat, tag.at.lon), tag.at);
      final size = tag.size / 2 * metersPerPixel;
      if (across <= size.width && up <= size.height) return id;
    }
    return null;
  }

  /// What was tapped. What is offered lies on top and wins.
  String? _featureAt(GeoPoint at, double reachM) {
    String? best;
    var least = reachM * 1.2;
    void consider(String id, List<GeoPoint> line, double weight) {
      final d = projectOnLine(at, line)?.distanceM;
      if (d == null || d * weight >= least) return;
      least = d * weight;
      best = id;
    }

    for (final o in _options) {
      if (!o.down) consider(o.featureId, o.line, 0.6);
    }
    for (final l in _tools!.map.lifts) {
      consider(l.id, l.line, 0.9);
    }
    for (final p in _tools!.map.pistes) {
      if (!p.isArea) consider(p.id, p.line, 1);
    }
    return best;
  }

  void _begin(RouteStart start) {
    final plan = _tools!.planner.begin(start);
    if (_tools!.planner.options(plan).isEmpty) return showMessage(context, RouteS.nothingAround);
    _set(plan);
  }

  Future<void> _startHere() async {
    final live = _services.recorder.live.value;
    if (RouteTools.ridingNow(live, _services.mapData) case (:final lift, :final down)) {
      return _begin(RouteStart(down ? lift.bottom : lift.top, lift: lift, atTop: !down));
    }
    final at = live.last?.geo ?? await _map.myLocation();
    if (!mounted) return;
    if (at == null) return showMessage(context, S.noPosition);
    _begin(_tools!.startFrom(at));
  }

  void _add(String id, {GeoPoint? near}) {
    final plan = _plan!;
    if (plan.steps.length + 1 >= maxRouteStops) return showMessage(context, RouteS.full);
    final next = _tools!.planner.add(plan, id, near: near);
    if (next == null) return showMessage(context, RouteS.noWay);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _set(next);
  }

  void _startOver() {
    final plan = _plan;
    _set(null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(RouteS.startedOver),
          action: SnackBarAction(
            label: RouteS.undo,
            onPressed: () {
              if (mounted) _set(plan);
            },
          ),
        ),
      );
  }

  Future<void> _openSaved() async {
    final route = await showSkiSheet<SharedRoute>(context, (_) => const SavedRoutesSheet());
    if (route == null || !mounted) return;
    final plan = _tools!.planner.fromStops(route.stops);
    if (plan == null) return showMessage(context, RouteS.unknown);
    _name = route.name;
    _set(plan);
  }

  /// When the route being changed began, if it has.
  DateTime? get _startedAt => switch (widget.change) {
    final route? when !(route.startAt ?? route.setAt).isAfter(uiNow()) =>
      route.startAt ?? route.setAt,
    _ => null,
  };

  Future<void> _finish() async {
    final done = await showSkiSheet<bool>(
      context,
      (_) => SaveRouteSheet(plan: _plan!, name: _name, startedAt: _startedAt),
    );
    if (done != true || !mounted) return;
    widget.watch.draft = null;
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: RouteMap(
              watch: widget.watch,
              controller: _map,
              initialFit: _initialFit,
              padding: _padding,
              creditsBottom: _panelHeight,
              friends: false,
              lines: _lines,
              pin: plan?.start.place,
              pinLabel: RouteS.start,
              tags: _tags.values.toList(),
              onTapAt: _onTapAt,
              onPanned: () => _touched = true,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: HeightReporter(
              onHeight: (height) => _barHeight = height,
              child: _TopBar(
                title: _tools == null
                    ? S.mapLoading
                    : plan == null
                    ? RouteS.tapStart
                    : _options.isEmpty
                    ? RouteS.end
                    : RouteS.tapNext,
                onStartOver: plan == null || plan.steps.isEmpty ? null : _startOver,
              ),
            ),
          ),
          if (plan == null)
            Positioned(
              right: 14,
              bottom: _panelHeight + 14,
              child: MapButton(
                icon: Icons.my_location_rounded,
                label: S.locateMe,
                onPressed: _goToMe,
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: HeightReporter(
              onHeight: (height) {
                if (!mounted) return;
                setState(() => _panelHeight = height);
                WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
              },
              child: plan == null
                  ? StartPanel(
                      onStartHere: _tools == null ? null : _startHere,
                      onSaved: _tools == null ? null : _openSaved,
                    )
                  : PlanPanel(
                      plan: plan,
                      options: _options,
                      planner: _tools!.planner,
                      onAdd: _add,
                      onUndo: () => _set(plan.undo),
                      onFinish: plan.steps.isEmpty ? null : _finish,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _goToMe() async {
    _touched = true;
    final at = _services.recorder.live.value.last?.geo ?? await _map.myLocation();
    if (!mounted) return;
    at == null ? showMessage(context, S.noPosition) : _map.moveTo(at);
  }
}

/// Says what to do next, large enough to read at a glance.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onStartOver});

  final String title;
  final VoidCallback? onStartOver;

  @override
  Widget build(BuildContext context) => HeaderBlock(
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
        child: Row(
          children: [
            const CloseButton(),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Builder(
                  builder: (context) => Text(title, style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
            ),
            if (onStartOver != null)
              IconButton(
                tooltip: RouteS.startOver,
                onPressed: onStartOver,
                icon: const Icon(Icons.restart_alt_rounded),
              ),
          ],
        ),
      ),
    ),
  );
}
