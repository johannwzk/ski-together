import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/height_reporter.dart';
import '../common/screen_clock.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../help/help_band.dart';
import '../map/map_hit.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../pistemap/picture_scene.dart';
import '../pistemap/piste_map_notes.dart';
import '../pistemap/piste_map_sheet.dart';
import '../pistemap/piste_map_surface.dart';
import '../pistemap/piste_mode.dart';
import '../recording/issues.dart';
import '../recording/recording_notes.dart';
import '../route/route_watch.dart';
import '../route/way_page.dart';
import '../services.dart';
import '../settings/about_page.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'friend_status.dart';
import 'layers_sheet.dart';
import 'lift_sheet.dart';
import 'live_track.dart';
import 'map_buttons.dart';
import 'meet_here_sheet.dart';
import 'meet_point_sheet.dart';
import 'meet_title.dart';
import 'panel.dart';
import 'piste_sheet.dart';
import 'place_sheet.dart';
import 'quick_stats.dart';
import 'search_page.dart';

/// The map with everybody on it, and the panel below.
class TogetherTab extends StatefulWidget {
  const TogetherTab({super.key, required this.issues, required this.onBack});

  final RecordingIssues issues;

  /// Android's back when nobody is being watched.
  final VoidCallback onBack;

  @override
  State<TogetherTab> createState() => _TogetherTabState();
}

/// Friends this near are on the same slopes.
const _sameAreaM = 15000.0;

/// Shown until anything better is known.
const _alps = [GeoPoint(45.7, 6.5), GeoPoint(47.8, 13.6)];

class _TogetherTabState extends State<TogetherTab> with ScreenClock {
  final _map = SkiMapController();
  final _panel = DraggableScrollableController();
  late final AppServices _services;
  late final LiveTrack _track;
  late final RouteWatch _route;
  late final PisteMode _pisteMode;
  late final List<GeoPoint> _initialFit;
  var _coloring = PisteColoring.difficulty;
  List<List<GeoPoint>> _highlight = const [];

  /// The hut that [_highlight] is a ring around.
  GeoPoint? _marked;

  /// Where the map looks.
  GeoPoint? _center;
  bool _ready = false;

  /// Somebody has moved the map, which then stays where it is.
  bool _touched = false;

  /// The map goes along with me while recording, until somebody moves it.
  bool _withMe = false;

  /// The friend being watched, and whether the map still goes along.
  String? _followed;
  bool _goAlong = false;

  /// The panel is about to go to its rest, unless a finger moves it before.
  bool _settling = false;

  /// The map goes to my position once it is known.
  bool _seekMe = false;
  late RecorderStatus _status;
  late bool _located;

  /// Share of the height the panel covers now.
  final _covered = ValueNotifier<double?>(null);

  /// How high the panel wants to be at rest. The first value is a guess.
  double _restHeight = 180;

  int _ticks = 0;
  Timer? _firstFix;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _services = context.services;
    _track = LiveTrack(_services.recorder);
    _route = RouteWatch(_services, widget.issues);
    _pisteMode = PisteMode(maps: _services.pisteMaps, recorder: _services.recorder, map: _map);
    _status = _services.recorder.live.value.status;
    _located = widget.issues.locationAllowed;
    _withMe = _status != RecorderStatus.idle;
    _seekMe = _withMe && _ownPosition == null;
    final known = _aroundMe();
    _initialFit = known.isNotEmpty ? known : _areaOr(_alps);
    if (known.isEmpty) _goToFirstFix();
    _panel.addListener(_onPanel);
    _services.recorder.live.addListener(_onLive);
    widget.issues.addListener(_onIssues);
    _services.group.showMeet.addListener(_onShowMeet);
    _onShowMeet();
    _services.group.showMember.addListener(_onShowMember);
    _onShowMember();
    if (_ownPosition case final at?) unawaited(_services.mapData.ensureAround(at));
  }

  @override
  void dispose() {
    if (_ready) {
      _services.recorder.live.removeListener(_onLive);
      widget.issues.removeListener(_onIssues);
      _services.group.showMeet.removeListener(_onShowMeet);
      _services.group.showMember.removeListener(_onShowMember);
      _track.dispose();
      _route.dispose();
      _pisteMode.dispose();
      _firstFix?.cancel();
    }
    _panel.dispose();
    _covered.dispose();
    super.dispose();
  }

  /// A friend on the way moves on the map, the rest only grows older: so that
  /// "3 min ago" goes on counting while nothing else happens.
  @override
  Duration get every => Duration(seconds: _followed == null ? 15 : 2);

  @override
  void onClock() {
    setState(() {});
    if (_ticks++ % 5 == 0) _showFollowed();
  }

  void _follow(String? id) {
    if (id == _followed) return _showFollowed(again: true);
    setState(() => _followed = id);
    if (id != null) _withMe = false;
    _ticks = 1;
    restartClock();
    _settling = true;
    unawaited(_settle(id));
  }

  /// Once the panel knows how high it has to be for them.
  Future<void> _settle(String? id) async {
    for (var i = 0; i < 3; i++) {
      await SchedulerBinding.instance.endOfFrame;
    }
    if (!mounted || id != _followed) return;
    if (_settling && _panel.isAttached) {
      unawaited(
        _panel.animateTo(_rest, duration: const Duration(milliseconds: 220), curve: Curves.easeOut),
      );
    }
    _showFollowed(again: true);
  }

  Member? get _followedMember => _watchable(_followed);

  /// Whoever has a place on the map, or needs help wherever they are.
  Member? _watchable(String? id) {
    final m = _services.group.view.value.others.where((m) => m.id == id).firstOrNull;
    if (m == null || m.help != null) return m;
    return m.paused || m.position == null ? null : m;
  }

  /// The way they have ahead, inside the part of the map that can be seen.
  void _showFollowed({bool again = false}) {
    final member = _followedMember;
    if (again) _goAlong = _touched = true;
    if (member == null || !_goAlong || !_inFront) return;
    if (member.help != null) return _showHelp(member);
    final f = forecastOf(member, _services.mapData)!;
    _show(f.point, [f.lastPoint, ...f.ahead]);
  }

  /// Where help is needed, and me if I am anywhere near.
  void _showHelp(Member member) {
    final at = helpPlace(member)?.geo;
    if (at == null) return;
    final me = _ownPosition;
    _show(at, [if (me != null && distanceM(me, at) < _sameAreaM) me]);
  }

  void _show(GeoPoint at, List<GeoPoint> others) {
    final all = [at, ...others];
    if (others.every((p) => distanceM(p, at) < 100)) {
      _map.moveTo(at);
    } else {
      _map.fit(all, padding: _mapPadding());
    }
  }

  List<GeoPoint> _areaOr(List<GeoPoint> fallback) {
    final lifts = _services.mapData.view.value.map.lifts;
    if (lifts.isEmpty) return fallback;
    // The region around the phone may hold many areas; the first one is enough.
    final area = lifts.first.areaIds.firstOrNull;
    return [
      for (final l in lifts)
        if (area == null || l.areaIds.contains(area)) ...[l.bottom, l.top],
    ];
  }

  GeoPoint? get _ownPosition => _services.recorder.live.value.last?.geo;

  /// Own position and everybody with a fresh one; old ones only if there is nobody else.
  List<GeoPoint> _everybody() {
    final view = _services.group.view.value;
    final others = view.others.where((m) => m.position != null && !m.paused).toList();
    final fresh = others.where((m) => !isOld(m.position!));
    return [
      ?_ownPosition,
      for (final m in fresh.isEmpty ? others : fresh) m.position!.geo,
      ?view.group?.meet?.geo,
    ];
  }

  /// My position with the friends who are in the same area; without mine, everybody.
  List<GeoPoint> _aroundMe() {
    final everybody = _everybody();
    final me = _ownPosition;
    if (me == null) return everybody;
    return [
      for (final p in everybody)
        if (distanceM(me, p) < _sameAreaM) p,
    ];
  }

  /// After Start the map shows where I am, and keeps me in its free part.
  void _onLive() {
    final status = _services.recorder.live.value.status;
    if (_status == RecorderStatus.idle && status != RecorderStatus.idle && _mayGoToMe) {
      _touched = false;
      _withMe = _seekMe = true;
    }
    _status = status;
    final last = _services.recorder.live.value.last;
    if (last == null || uiNow().difference(last.time).inMinutes > 1) return;
    if (!_seekMe) return _keepMeInView(last.geo);
    _seekMe = false;
    if (_touched) return;
    final all = _aroundMe();
    if (all.length > 1) {
      _map.fit(all, padding: _mapPadding());
    } else {
      _map.moveTo(last.geo);
    }
  }

  /// A recording that begins by itself takes the map from nobody who looks around.
  bool get _mayGoToMe =>
      _followed == null && (!_touched || !_onScreen || !TickerMode.valuesOf(context).enabled);

  void _onStart() => _touched = false;

  bool get _onScreen =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
      AppLifecycleState.resumed;

  /// No sheet about a lift, piste or place is open, and no planner.
  bool get _inFront => ModalRoute.of(context)?.isCurrent ?? true;

  void _keepMeInView(GeoPoint me) {
    if (_withMe && _onScreen && _inFront) _map.keepInView(me, padding: _freePart());
  }

  /// The panel also tells of a new size in the middle of a build, when nothing may be redrawn.
  void _onPanel() {
    void tell() {
      if (mounted && _panel.isAttached) _covered.value = _panel.size;
    }

    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => tell());
    } else {
      tell();
    }
  }

  void _onIssues() {
    final located = widget.issues.locationAllowed;
    if (located && !_located && !_touched && _everybody().isEmpty) _goToFirstFix();
    _located = located;
  }

  /// Without a recording the phone may need a moment to know where it is.
  void _goToFirstFix() {
    var triesLeft = 8;
    _firstFix?.cancel();
    _firstFix = Timer.periodic(const Duration(milliseconds: 1500), (timer) async {
      if (_touched || triesLeft-- == 0) return timer.cancel();
      final at = await _map.myLocation();
      if (!mounted || at == null || !timer.isActive) return;
      timer.cancel();
      unawaited(_services.mapData.ensureAround(at));
      _services.offlineMap.located(at);
      _map.moveTo(at, minZoom: 13);
    });
  }

  void _leaveMap() {
    _touched = true;
    _goAlong = _withMe = false;
  }

  Future<void> _locate() async {
    _leaveMap();
    final at = _pisteMode.me ?? _ownPosition ?? await _map.myLocation();
    if (!mounted) return;
    if (at != null) {
      _withMe = true;
      if (_pisteMode.on && !_onPicture(at)) {
        final prepared = _pisteMode.view.picture?.panorama != null;
        return showMessage(context, prepared ? S.pisteMapNotHere : S.pisteMapNew);
      }
      _map.moveTo(at);
    } else {
      await widget.issues.check();
      if (!mounted) return;
      if (widget.issues.locationAllowed) {
        showMessage(context, S.noPosition);
      } else {
        await widget.issues.fix(RecordingIssue.locationPermission);
      }
    }
  }

  /// Whether the piste map shows this place.
  bool _onPicture(GeoPoint at) =>
      _pisteMode.placerFor(_services.mapData.view.value.map)?.place(at) != null;

  bool _isOnPicture(Find find) {
    final placer = _pisteMode.placerFor(_services.mapData.view.value.map);
    if (placer == null) return false;
    if (find.place case final place?) return placer.place(place.point) != null;
    return [?find.lift?.id, for (final s in find.sections) s.id].any(placer.isPaired);
  }

  /// From the normal map to the piste map and back.
  Future<void> _switchMap() async {
    if (_pisteMode.on) return _showNormalMap();
    if (_pisteMode.view.picture == null && !await PisteMapSheet.open(context)) return;
    if (mounted) _pisteMode.on = true;
  }

  void _showNormalMap() {
    if (!_pisteMode.on) return;
    _pisteMode.on = false;
    // It has stayed where it was.
    if (_withMe) {
      if (_ownPosition case final me?) _map.keepInView(me, padding: _freePart());
    }
  }

  void _fitAll() {
    _leaveMap();
    final all = _everybody();
    _map.fit(all.isEmpty ? _areaOr(_alps) : all, padding: _mapPadding());
  }

  Future<void> _onTap(MapHit? hit) async {
    _touched = true;
    if (_highlight.isNotEmpty) setState(_unmark);
    if (hit == null) return;
    if (hit.person case final person?) return _follow(person.id);
    if (hit.meet) return _openMeet();
    if (hit.place case final place?) {
      return showSkiSheet<void>(context, (_) => _placeSheet(place), dimmed: false);
    }
    final line = hit.lift?.line ?? hit.piste!.line;
    setState(() => _highlight = [line]);
    await showSkiSheet<void>(
      context,
      (_) => switch (hit.lift) {
        final lift? => _liftSheet(lift),
        _ => PisteSheet(
          piste: hit.piste!,
          onRoute: () => _wayTo(WayGoal.piste(pisteTitle(hit.piste!), [hit.piste!])),
        ),
      },
      dimmed: false,
    );
    if (mounted) setState(_unmark);
  }

  void _unmark() {
    _highlight = const [];
    _marked = null;
  }

  Widget _placeSheet(SkiPlace place) =>
      PlaceSheet(place: place, me: _ownPosition, onRoute: () => _wayTo(WayGoal.place(place)));

  Widget _liftSheet(Lift lift) => LiftSheet(lift: lift, onRoute: () => _wayTo(WayGoal.lift(lift)));

  Future<void> _wayTo(WayGoal goal) => WayPage.open(context, _route, goal);

  /// Shows on the map what was looked for, and what there is to know about it.
  Future<void> _search() async {
    final find = await Navigator.push<Find>(
      context,
      MaterialPageRoute(
        builder: (_) => SearchPage(me: _ownPosition, center: _center),
      ),
    );
    if (find == null || !mounted) return;
    _leaveMap();
    final place = find.place;
    final lines = place == null ? find.lines : [_ringAround(place.point)];
    if (!_isOnPicture(find)) _showNormalMap();
    // It stays marked until the next tap, so that it can still be found without the sheet.
    setState(() {
      _highlight = lines;
      _marked = place?.point;
    });
    const handleAndRim = 100.0;
    final highest = MediaQuery.sizeOf(context).height * 0.58;
    await showSkiSheet<void>(
      context,
      maxHeight: highest,
      (_) => HeightReporter(
        onHeight: (height) => _showAbove(math.min(height + handleAndRim, highest), lines),
        child: switch (find) {
          Find(:final place?) => _placeSheet(place),
          Find(:final lift?) => _liftSheet(lift),
          _ => PisteSheet(
            piste: find.piste!,
            find: find,
            onRoute: () => _wayTo(WayGoal.piste(findTitle(find), find.sections)),
          ),
        },
      ),
      dimmed: false,
    );
  }

  /// Fits [lines] into what an open sheet of this [height] leaves of the map.
  void _showAbove(double height, List<List<GeoPoint>> lines) {
    if (!mounted) return;
    final belowMap = MediaQuery.sizeOf(context).height - _height;
    _map.fit([
      for (final line in lines) ...line,
    ], padding: EdgeInsets.fromLTRB(48, 130, 48, math.max(0, height - belowMap)));
  }

  /// Marks a place, which has no line of its own.
  static List<GeoPoint> _ringAround(GeoPoint p) {
    const metres = 45.0, perDegree = 111320.0;
    final wide = perDegree * math.cos(p.lat * math.pi / 180);
    return [
      for (var i = 0; i <= 24; i++)
        GeoPoint(
          p.lat + metres / perDegree * math.cos(i * math.pi / 12),
          p.lon + metres / wide * math.sin(i * math.pi / 12),
        ),
    ];
  }

  Future<void> _onLongPress(GeoPoint? at) async {
    if (at == null) return showMessage(context, S.pisteMapHold);
    if (!_services.group.view.value.inGroup) return showMessage(context, S.meetNeedsGroup);
    setState(_unmark);
    await showSkiSheet<void>(context, (_) => MeetHereSheet(at: at, me: _ownPosition));
  }

  /// The shell leads here first; see [ShellState].
  Future<void> _onShowMeet() async {
    final asked = _services.group.showMeet;
    if (!asked.value) return;
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted || !asked.value) return;
    asked.value = false;
    _openMeet();
  }

  Future<void> _onShowMember() async {
    final asked = _services.group.showMember;
    if (asked.value == null) return;
    await SchedulerBinding.instance.endOfFrame;
    final id = asked.value;
    if (!mounted || id == null) return;
    asked.value = null;
    if (_watchable(id) != null) _follow(id);
  }

  void _openMeet() {
    final meet = _services.group.view.value.group?.meet;
    if (meet == null) return;
    _leaveMap();
    _map.moveTo(meet.geo);
    unawaited(showSkiSheet<void>(context, (_) => MeetPointSheet(me: _ownPosition), dimmed: false));
  }

  /// The friends, whoever is watched on top and also where they probably are.
  List<MapPerson> _people(GroupView view, Member? followed, Forecast? forecast) {
    MapPerson inNeed(Member m, GeoPoint at) =>
        MapPerson(id: m.id, name: m.name, color: m.color, at: at, note: S.noticeHelp(m.name));
    MapPerson person(Member m) => MapPerson(
      id: m.id,
      name: m.name,
      color: m.color,
      at: m.position!.geo,
      old: isOld(m.position!),
      note: isOld(m.position!) ? context.fmt.ago(m.position!.time) : null,
    );
    final people = [
      for (final m in view.others)
        if (m.help == null && m.position != null && m.id != followed?.id) person(m),
    ]..sort((a, b) => (a.old ? 0 : 1) - (b.old ? 0 : 1));
    // On top of everybody else.
    for (final m in view.others) {
      if (helpPlace(m)?.geo case final at?) people.add(inNeed(m, at));
    }
    if (followed == null || forecast == null) return people;
    final guessed =
        switch (forecast.state) {
          ForecastState.estimated || ForecastState.due => true,
          _ => false,
        } &&
        distanceM(forecast.lastPoint, forecast.point) > 30;
    return [
      ...people,
      if (guessed) ...[
        MapPerson(
          id: followed.id,
          name: followed.name,
          color: followed.color,
          at: followed.position!.geo,
          note: context.fmt.ago(followed.position!.time),
        ),
        MapPerson(
          id: followed.id,
          name: followed.name,
          color: followed.color,
          at: forecast.point,
          guessed: true,
          note: S.probablyHere,
        ),
      ] else
        person(followed),
    ];
  }

  List<TrackLine> _lines = const [];
  (List<TrackLine>, List<TrackLine>)? _linesOf;

  /// The route below my own track. The map draws again only for a new list.
  void _mergeLines() {
    final of = (_route.lines, _track.lines);
    if (of == _linesOf) return;
    _linesOf = of;
    _lines = [...of.$1, ...of.$2];
  }

  /// Room for the panel at rest and the numbers on top.
  EdgeInsets _mapPadding() => EdgeInsets.fromLTRB(56, 160, 108, _height * _rest + 40);

  /// What the numbers on top, the panel at rest and the buttons leave free.
  EdgeInsets _freePart() => EdgeInsets.fromLTRB(0, _headerRoom, 70, _height * _rest);

  /// About what the numbers on top need.
  static const _headerRoom = 120.0;

  double _height = 0;

  /// On a low screen the panel leaves enough of the map for two buttons.
  double get _rest =>
      (_restHeight / _height).clamp(0.2, (1 - (_headerRoom + 170) / _height).clamp(0.2, 0.55));

  @override
  Widget build(BuildContext context) {
    final demo = Services.of(context).demo;
    final me = context.settings;
    _track.color = memberColor(me.color);
    return RouteScope(
      watch: _route,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, box) {
            _height = box.maxHeight;
            return _content(demo: demo, settings: me);
          },
        ),
      ),
    );
  }

  Widget _content({required bool demo, required AppSettings settings}) => ListenableBuilder(
    listenable: Listenable.merge([
      _services.recorder.live,
      _services.group.view,
      _services.mapData.view,
      _track,
      _route,
      _pisteMode,
      widget.issues,
    ]),
    builder: (context, _) {
      final live = _services.recorder.live.value;
      final view = _services.group.view.value;
      final mapData = _services.mapData.view.value;
      final meet = view.group?.meet;
      _mergeLines();
      final followed = _followedMember;
      final forecast = followed == null || followed.help != null
          ? null
          : forecastOf(followed, _services.mapData);
      MapScene scene({required List<TrackLine> track, required GeoPoint? me}) => MapScene(
        skiMap: mapData.map,
        coloring: _coloring,
        steepness: settings.steepness,
        hardest: context.hardestShown,
        track: track,
        people: _people(view, followed, forecast),
        me: me,
        meColor: settings.color,
        meet: meet?.geo,
        meetLabel: meet == null ? '' : meetTitle(meet.label),
        highlight: _highlight.isNotEmpty
            ? _highlight
            : [if (forecast != null && forecast.ahead.isNotEmpty) forecast.ahead],
        marked: _marked,
      );
      final picture = _pisteMode.on ? _pisteMode.view.picture : null;
      // My own track would cover the numbers of the pistes.
      final pictureScene = picture == null
          ? null
          : _pisteMode.sceneOf(scene(track: _route.lines, me: _pisteMode.me));
      return PopScope(
        canPop: !TickerMode.valuesOf(context).enabled,
        onPopInvokedWithResult: (popped, _) {
          // Behind another tab this is none of the map's business.
          if (popped || !TickerMode.valuesOf(context).enabled) return;
          followed == null ? widget.onBack() : _follow(null);
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: SkiMapView(
                keepsDrags: true,
                controller: _map,
                initialFit: _initialFit,
                padding: _mapPadding(),
                nativeLocation: !demo && widget.issues.locationAllowed,
                onTap: _onTap,
                onLongPress: _onLongPress,
                onMoved: (center) {
                  _center = center;
                  unawaited(_services.mapData.ensureAround(center));
                  _services.pisteMaps.lookAt(center);
                },
                onPanned: _leaveMap,
                scene: scene(track: _lines, me: demo ? live.last?.geo : null),
              ),
            ),
            if (picture != null)
              Positioned.fill(
                child: PisteMapSurface(
                  picture: picture,
                  scene: pictureScene!,
                  placer: _pisteMode.placerFor(mapData.map),
                  controller: _map,
                  padding: _mapPadding(),
                  meIsOld: _pisteMode.meIsOld,
                  onTap: _onTap,
                  onLongPress: _onLongPress,
                  onPanned: _leaveMap,
                ),
              ),
            Column(
              children: [
                if (QuickStats.isNeeded(context, live))
                  QuickStats(live: live)
                else
                  _StatusBarStrip(issues: widget.issues),
                const HelpBand(),
                RecordingNotes(issues: widget.issues, live: live),
                Expanded(child: _aboveThePanel(context, mapData, pictureScene)),
              ],
            ),
            NotificationListener<ScrollStartNotification>(
              onNotification: (start) {
                if (start.dragDetails != null) _settling = false;
                return false;
              },
              child: TogetherPanel(
                controller: _panel,
                rest: _rest,
                onRestHeight: (height) => setState(() => _restHeight = height),
                issues: widget.issues,
                onStart: _onStart,
                me: _ownPosition,
                followed: followed,
                onFollow: _follow,
                onMeet: _openMeet,
              ),
            ),
          ],
        ),
      );
    },
  );

  Future<void> _chooseLayers() async {
    final picked = await showSkiSheet<PisteColoring>(context, (_) => LayersSheet(value: _coloring));
    if (picked != null) setState(() => _coloring = picked);
  }

  /// Buttons and map credits ride on the panel until it is half open, then give way.
  Widget _aboveThePanel(BuildContext context, MapDataView mapData, PictureScene? picture) =>
      LayoutBuilder(
        builder: (context, box) => ValueListenableBuilder(
          valueListenable: _covered,
          builder: (context, covered, child) {
            final share = covered ?? _rest;
            final hidden = share > panelMiddle + 0.01;
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: math.min(share, panelMiddle) * _height,
                  child: IgnorePointer(
                    ignoring: hidden,
                    child: AnimatedOpacity(
                      opacity: hidden ? 0 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: child,
                    ),
                  ),
                ),
              ],
            );
          },
          child: MapButtons(
            height: box.maxHeight * (1 - _rest) - _headerRoom - 14,
            notes: picture == null
                ? _MapNotes(mapData: mapData)
                : PisteMapNotes(view: _pisteMode.view, scene: picture),
            buttons: [
              (icon: Icons.search_rounded, label: S.search, onPressed: _search),
              if (picture != null)
                (icon: Icons.map_outlined, label: S.normalMap, onPressed: _switchMap)
              else ...[
                (icon: Icons.layers_outlined, label: S.layers, onPressed: _chooseLayers),
                if (_pisteMode.view.here != null)
                  (icon: Icons.landscape_outlined, label: S.pisteMap, onPressed: _switchMap),
              ],
              if (_services.group.view.value.others.isNotEmpty)
                (icon: Icons.groups_outlined, label: S.fitAll, onPressed: _fitAll),
              (icon: Icons.my_location_rounded, label: S.locateMe, onPressed: _locate),
            ],
          ),
        ),
      );
}

/// Keeps the clock and battery of the phone readable over the map.
class _StatusBarStrip extends StatelessWidget {
  const _StatusBarStrip({required this.issues});

  /// Their banner starts right below.
  final RecordingIssues issues;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: issues,
    builder: (context, _) {
      final height = SizedBox(height: MediaQuery.paddingOf(context).top, width: double.infinity);
      return issues.urgent.isNotEmpty
          ? ColoredBox(color: context.colors.warnFill, child: height)
          : HeaderBlock(child: height);
    },
  );
}

/// Map credits, required by the licences, and whether the ski map is current.
class _MapNotes extends StatelessWidget {
  const _MapNotes({required this.mapData});

  final MapDataView mapData;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.labelSmall!;
    final note = switch (mapData.status) {
      MapDataStatus.loading when mapData.map.isEmpty => S.mapLoading,
      MapDataStatus.offline => mapData.map.isEmpty ? S.mapMissing : S.mapOffline,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(10)),
            child: Text(note, style: style.copyWith(color: c.ink)),
          ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () =>
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AboutPage())),
          child: Container(
            color: c.surface,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(S.attribution, style: style.copyWith(fontSize: 11)),
          ),
        ),
      ],
    );
  }
}
