import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../../group/group_notices.dart';
import '../clock.dart';
import '../common/height_reporter.dart';
import '../common/screen_clock.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../help/help_band.dart';
import '../help/help_page.dart';
import '../map/crowds.dart';
import '../map/map_hit.dart';
import '../map/map_scene.dart';
import '../map/place_sign.dart';
import '../map/ski_map_view.dart';
import '../pistemap/picture_scene.dart';
import '../pistemap/piste_map_notes.dart';
import '../pistemap/piste_map_sheet.dart';
import '../pistemap/piste_map_surface.dart';
import '../pistemap/piste_mode.dart';
import '../recording/issues.dart';
import '../recording/recording_notes.dart';
import '../route/goal_actions.dart';
import '../route/pick_band.dart';
import '../route/remove_route.dart';
import '../route/route_goal.dart';
import '../route/route_picker.dart';
import '../route/route_strings.dart';
import '../route/route_tools.dart';
import '../route/route_watch.dart';
import '../route/search_sign.dart';
import '../route/share_route.dart';
import '../services.dart';
import '../settings/about_page.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'crowd_sheet.dart';
import 'friend_status.dart';
import 'layers_sheet.dart';
import 'lift_sheet.dart';
import 'live_track.dart';
import 'map_buttons.dart';
import 'meet_button.dart';
import 'meet_here_sheet.dart';
import 'meet_point_sheet.dart';
import 'meet_title.dart';
import 'meeting.dart';
import 'panel.dart';
import 'people_watch.dart';
import 'piste_sheet.dart';
import 'quick_stats.dart';
import 'save_place_sheet.dart';
import 'search_page.dart';
import 'spot_sheet.dart';

/// The map with everybody on it, and the panel below.
class TogetherTab extends StatefulWidget {
  const TogetherTab({
    super.key,
    required this.issues,
    required this.onBack,
    required this.onMapOnly,
  });

  final RecordingIssues issues;

  /// Android's back when nobody is being watched.
  final VoidCallback onBack;

  /// Whether the panel is all the way down, where nobody reads what friends say.
  final ValueChanged<bool> onMapOnly;

  @override
  State<TogetherTab> createState() => _TogetherTabState();
}

/// Friends this near are on the same slopes.
const _sameAreaM = 15000.0;

/// How close the map looks at first, and after "Go to my position".
const _firstZoom = 13.0, _meZoom = 14.5;

/// Shown until anything better is known.
const _alps = [GeoPoint(45.7, 6.5), GeoPoint(47.8, 13.6)];

class _TogetherTabState extends State<TogetherTab> with ScreenClock {
  final _map = SkiMapController();
  final _panel = DraggableScrollableController();
  late final AppServices _services;
  late final LiveTrack _track;
  late final RouteWatch _route;
  late final PisteMode _pisteMode;
  late final PeopleWatch _people;
  late final List<GeoPoint> _initialFit;
  var _coloring = PisteColoring.difficulty;
  List<List<GeoPoint>> _highlight = const [];

  /// The place that [_highlight] is a ring around.
  GeoPoint? _ringed;

  /// The point a finger has just picked.
  GeoPoint? _spot;
  int _marks = 0;

  /// Whether taps are making a route.
  bool _picks = false;

  /// The group's route was shown when they began, and the own one below it.
  bool _hadGroups = false;
  SharedRoute? _ownBefore;

  /// Where pistes meet, and the map they were worked out for.
  List<Junction> _junctions = const [];
  SkiMap? _junctionsOf;

  /// Where the map looks. It only says so once it has moved.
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

  /// It was a finger that moved the panel last, and whether it is still there.
  bool _byHand = false, _finger = false;

  /// The panel rests all the way down, not in the middle.
  late bool _low;

  /// The map goes to my position once it is known.
  bool _seekMe = false;
  late RecorderStatus _status;
  late bool _located;

  /// Share of the height the panel covers now.
  final _covered = ValueNotifier<double?>(null);

  /// How high the panel wants to be at its lower two stops. The first values are guesses.
  double _lowHeight = 101, _middleHeight = 310;

  int _ticks = 0;

  /// Sheets about something on the map that are open.
  int _sheets = 0;

  /// How close the map looks at me once the phone knows where it is, while it waits for that.
  double? _seekZoom;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _services = context.services;
    _track = LiveTrack(_services.recorder);
    _route = RouteWatch(_services, widget.issues)
      ..onArrived = () {
        if (mounted) unawaited(routeArrived(context, _route));
      };
    _pisteMode = PisteMode(maps: _services.pisteMaps, recorder: _services.recorder, map: _map);
    _people = PeopleWatch(_services, _map)..awake = isOnScreen;
    _route.picker
      ..locate = _myPosition
      ..addListener(_onPicker);
    _map.camera.addListener(_loadJunctions);
    _map.phone.addListener(_onPhone);
    _services.mapData.view.addListener(_loadJunctions);
    _low = _services.settings.settings.value.panelLow;
    _status = _services.recorder.live.value.status;
    _located = widget.issues.locationAllowed;
    _withMe = _status != RecorderStatus.idle;
    _seekMe = _withMe && _ownPosition == null;
    final known = _aroundMe();
    _initialFit = known.isNotEmpty ? known : _areaOr(_alps);
    if (known.isEmpty) _seekZoom = _firstZoom;
    _panel.addListener(_onPanel);
    _services.recorder.live.addListener(_onLive);
    widget.issues.addListener(_onIssues);
    _services.group.showMeet.addListener(_onShowMeet);
    _onShowMeet();
    _services.group.showMember.addListener(_onShowMember);
    _onShowMember();
    if (_ownPosition case final at?) unawaited(_services.mapData.ensureAround(at));
    if (_lookedAt case final at?) scheduleMicrotask(() => _services.pisteMaps.lookAt(at));
  }

  @override
  void dispose() {
    if (_ready) {
      _services.recorder.live.removeListener(_onLive);
      widget.issues.removeListener(_onIssues);
      _services.group.showMeet.removeListener(_onShowMeet);
      _services.group.showMember.removeListener(_onShowMember);
      _map.camera.removeListener(_loadJunctions);
      _map.phone.removeListener(_onPhone);
      _services.mapData.view.removeListener(_loadJunctions);
      _track.dispose();
      _route.dispose();
      _pisteMode.dispose();
      _people.dispose();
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
  void onScreen() {
    if (_ready) _people.awake = isOnScreen;
  }

  @override
  void onClock() {
    setState(() {});
    _people.refresh();
    // A day of long ago may have taken the place of this map, or reception was missing. Both
    // ask for nothing while all is there, and once a minute at most.
    if (_lookedAt case final at?) {
      unawaited(_services.mapData.ensureAround(at));
      _services.pisteMaps.lookAt(at);
    }
    if (_ticks++ % 5 == 0) _showFollowed();
  }

  void _follow(String? id) {
    if (id == _followed) return _showFollowed(again: true);
    setState(() => _followed = id);
    _people.followed = id;
    // Who taps on somebody wants to read about them, and then have the map back as it was.
    _rests(low: id == null && _services.settings.settings.value.panelLow);
    if (id != null) _withMe = false;
    _seekZoom = null;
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
    if (_settling && _panel.isAttached) unawaited(_panelToRest());
    _settling = false;
    if (_picks) return _showRouteAhead();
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
    if (again) {
      _goAlong = true;
      _touch();
    }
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

  /// Where the map looks, as far as that is known.
  GeoPoint? get _lookedAt =>
      _center ?? _ownPosition ?? (identical(_initialFit, _alps) ? null : _initialFit.first);

  GeoPoint? get _ownPosition => _services.recorder.live.value.last?.geo;

  /// Own position and everybody with a fresh one; old ones only if there is nobody else.
  List<GeoPoint> _everybody() {
    final view = _services.group.view.value;
    final others = view.others.where((m) => m.position != null && !m.paused).toList();
    final fresh = others.where((m) => !isOld(m.position!));
    return [
      ?_ownPosition,
      for (final m in fresh.isEmpty ? others : fresh) m.position!.geo,
      ?currentMeet(view.group, uiNow())?.geo,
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
    if (status != RecorderStatus.idle) _seekZoom = null;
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
    if (_withMe && !_picks && _onScreen && _inFront) _map.keepInView(me, padding: _freePart());
  }

  /// The panel also tells of a new size in the middle of a build, when nothing may be redrawn.
  void _onPanel() {
    void tell() {
      if (!mounted || !_panel.isAttached) return;
      _covered.value = _panel.size;
      _onStop();
    }

    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => tell());
    } else {
      tell();
    }
  }

  void _onFingerGone() {
    _finger = false;
    _onStop();
  }

  void _onStop() {
    if (!_byHand || _finger || _picks || !_panel.isAttached) return;
    const near = 0.004;
    if (_panel.size <= _lowShare + near) _leaveAt(low: true);
    if (_panel.size >= _middleShare - near) _leaveAt(low: false);
  }

  /// The panel stays where a finger has left it, also in the next days.
  void _leaveAt({required bool low}) {
    if (low == _low) return;
    setState(() => _rests(low: low));
    _keepRest();
  }

  void _keepRest() {
    final settings = _services.settings;
    if (_followed != null || settings.settings.value.panelLow == _low) return;
    unawaited(settings.update(settings.settings.value.copyWith(panelLow: _low)));
  }

  void _rests({required bool low}) {
    _low = low;
    widget.onMapOnly(low);
  }

  Future<void> _raisePanel() async {
    setState(() => _rests(low: false));
    await _panelToRest();
    // Not before: new settings draw the whole app again, which would stop it on its way.
    if (mounted) _keepRest();
  }

  void _onPanelHeights(double low, double middle) {
    final rested = _panel.isAttached && !_finger && (_panel.size - _rest).abs() < 0.004;
    setState(() {
      _lowHeight = low;
      _middleHeight = middle;
    });
    if (_settling) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_panel.isAttached || _finger || _settling) return;
      if (rested) return _panel.jumpTo(_rest);
      // On its way, and there is another height to go to.
      if (!_byHand) unawaited(_panelToRest());
    });
  }

  void _onIssues() {
    final located = widget.issues.locationAllowed;
    if (located && !_located && !_touched && _everybody().isEmpty) _seekZoom = _firstZoom;
    _located = located;
  }

  /// Without a recording the phone may need a moment to know where it is.
  void _onPhone() {
    final zoom = _seekZoom;
    final at = _map.phone.value?.geo;
    if (zoom == null || at == null) return;
    // An old place is better than none, but a new one may follow.
    if (_map.phoneIsNew) _seekZoom = null;
    unawaited(_services.mapData.ensureAround(at));
    _services.offlineMap.located(at);
    _map.moveTo(at, minZoom: zoom);
  }

  void _leaveMap() {
    _touch();
    _goAlong = _withMe = false;
  }

  void _touch() {
    _touched = true;
    _seekZoom = null;
  }

  Future<GeoPoint?> _myPosition() async => _ownPosition ?? await _map.myLocation();

  Future<void> _locate() async {
    _leaveMap();
    if (_ownPosition == null && !_map.phoneIsNew) _seekZoom = _meZoom;
    final at = _pisteMode.me ?? await _myPosition();
    if (!mounted) return;
    if (at != null) {
      _withMe = true;
      if (_pisteMode.on && !_onPicture(at)) {
        final prepared = _pisteMode.view.picture?.panorama != null;
        showMessage(context, prepared ? S.pisteMapNotHere : S.pisteMapNew);
        await _showNormalMap();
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
    if (!mounted) return;
    _pisteMode.on = true;
    unawaited(_loadJunctions());
  }

  Future<void> _showNormalMap() async {
    if (!_pisteMode.on) return;
    _pisteMode.on = false;
    // Until then the piste map is the one that moves.
    await SchedulerBinding.instance.endOfFrame;
    // It has stayed where it was.
    if (mounted && _withMe) {
      if (_ownPosition case final me?) _map.keepInView(me, padding: _freePart());
    }
  }

  void _fitAll() {
    _leaveMap();
    final all = _everybody();
    _map.fit(all.isEmpty ? _areaOr(_alps) : all, padding: _mapPadding());
  }

  Future<void> _onTap(MapHit? hit) async {
    _touch();
    if (_highlight.isNotEmpty) setState(_unmark);
    if (hit?.person case final person?) return _follow(person.id);
    if (hit?.crowd case final crowd?) return _openCrowd(crowd, parts: hit!.parts);
    final picks = _route.picker.picking != null;
    if (hit == null) return picks ? showMessage(context, RouteS.nothingHere) : null;
    if (hit.meet && !picks) return _openMeet();
    final goal = _goalOf(hit);
    if (picks) return _pick(goal);
    final at = goal.points.first.at;
    await _marked(
      () => _showSheet(_sheetOf(hit, goal), (padding) {
        _map.keepInView(hit.at ?? at, padding: padding);
      }),
      line: hit.lift?.line ?? hit.piste?.line,
      at: hit.lift == null ? at : null,
    );
  }

  /// Goes near enough to see them one by one, or says who they are.
  Future<void> _openCrowd(MapCrowd crowd, {required bool parts}) async {
    _leaveMap();
    if (parts) {
      final places = [for (final p in crowd.people) p.at];
      return _map.fit(places, padding: _mapPadding(), maxZoom: partingZoom);
    }
    await _overThePanel(
      CrowdSheet(ids: [for (final p in crowd.people) p.id], me: _ownPosition, onFollow: _follow),
    );
  }

  void _unmark() {
    _highlight = const [];
    _ringed = null;
  }

  /// Tells [show] how much of the map stays free next to the sheet, for what it is about.
  Future<void> _showSheet(Widget sheet, void Function(EdgeInsets padding) show) {
    const handleAndRim = 100.0;
    final screen = MediaQuery.sizeOf(context).height;
    final highest = screen * 0.58, belowMap = screen - _height;
    return _overThePanel(
      maxHeight: highest,
      HeightReporter(
        onHeight: (height) {
          if (!mounted) return;
          final covered = math.min(height + handleAndRim, highest) - belowMap;
          final buttons = _behindButtons;
          show(
            EdgeInsets.fromLTRB(
              28,
              _topRoom + 10,
              28 + buttons.right,
              math.max(covered, _height * _rest + buttons.bottom),
            ),
          );
        },
        child: sheet,
      ),
    );
  }

  /// Covers the panel, so that there is one thing to read. The buttons go, since
  /// a tap next to the sheet only closes it.
  Future<void> _overThePanel(Widget sheet, {double maxHeight = double.infinity}) async {
    if (_panel.isAttached && _panel.size > _rest) unawaited(_panelToRest());
    final panel = MediaQuery.sizeOf(context).height - _height * (1 - _rest);
    setState(() => _sheets++);
    await showSkiSheet<void>(
      context,
      (_) => sheet,
      dimmed: false,
      minHeight: panel,
      maxHeight: math.max(panel, maxHeight),
    );
    if (mounted) setState(() => _sheets--);
  }

  Future<void> _panelToRest() {
    _byHand = false;
    return _panel.animateTo(
      _rest,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  RouteGoal _goalOf(MapHit hit) => switch (hit) {
    MapHit(:final place?) => RouteGoal.place(place),
    MapHit(:final own?) => _ownGoal(own),
    MapHit(:final junction?) => RouteGoal.junction(junction),
    MapHit(:final lift?) => RouteGoal.lift(lift),
    MapHit(:final piste?) => RouteGoal.pisteAt(piste, hit.at!),
    _ => _meetGoal(_services.group.view.value.group!.meet!),
  };

  RouteGoal _ownGoal(OwnPlace own) => RouteGoal.spot(own.at, own.label);

  RouteGoal _meetGoal(MeetPoint meet) => RouteGoal.spot(meet.geo, meet.label);

  Widget _sheetOf(MapHit hit, RouteGoal goal) => switch (hit) {
    MapHit(:final place?) => _placeSheet(place),
    MapHit(:final own?) => _ownSheet(own),
    MapHit(:final junction?) => SpotSheet.junction(
      junction,
      me: _ownPosition,
      actions: _actions(goal, meet: _meetButton(goal)),
    ),
    MapHit(:final lift?) => _liftSheet(lift, at: hit.at),
    _ => PisteSheet(
      piste: hit.piste!,
      actions: _actions(goal, meet: _meetAnywhere(goal.points.first.at)),
    ),
  };

  Widget _placeSheet(SkiPlace place) {
    final goal = RouteGoal.place(place);
    return SpotSheet.place(
      place,
      me: _ownPosition,
      actions: _actions(goal, meet: place.kind == PlaceKind.toilets ? null : _meetButton(goal)),
    );
  }

  Widget _ownSheet(OwnPlace own) {
    final goal = _ownGoal(own);
    return SpotSheet(
      title: goal.name,
      icon: ownPlaceIcon,
      text: S.findKinds[FindKind.own],
      at: own.at,
      me: _ownPosition,
      actions: _actions(
        goal,
        meet: _meetButton(goal),
        mark: (
          label: RouteS.deletePlace,
          icon: Icons.delete_outline_rounded,
          onPressed: () => _deletePlace(own),
        ),
      ),
    );
  }

  Future<void> _savePlace(GeoPoint at, String label) => _marked(() async {
    final typed = await showSkiSheet<String>(context, (_) => SavePlaceSheet(suggested: label));
    if (typed == null) return;
    final routes = _services.routes, book = routes.book.value;
    await routes.update(book.mark([OwnPlace(at, typed), ...book.places]));
  }, at: at);

  Future<void> _deletePlace(OwnPlace own) async {
    final routes = _services.routes, book = routes.book.value;
    await routes.update(book.mark([...book.places]..remove(own)));
    if (!mounted) return;
    showMessage(
      context,
      RouteS.placeDeleted,
      undo: () => routes.update(routes.book.value.mark(book.places)),
    );
  }

  /// People meet at a station, not halfway up.
  Widget _liftSheet(Lift lift, {GeoPoint? at}) {
    const stationM = 120.0;
    final name = liftTitle(lift, texts: sentTexts);
    final station = at == null
        ? null
        : [
            (lift.top, sentTexts.liftTop(name)),
            (lift.bottom, sentTexts.liftBottom(name)),
          ].where((end) => distanceM(end.$1, at) < stationM).firstOrNull;
    return LiftSheet(
      lift: lift,
      actions: _actions(
        RouteGoal.lift(lift),
        meet: station == null ? null : _meetButton(RouteGoal.spot(station.$1, station.$2)),
      ),
    );
  }

  Widget _actions(RouteGoal goal, {Widget? meet, PlaceMark? mark}) => GoalActions(
    onRoute: () => _routeTo(goal),
    onAdd: _route.route == null || (_route.forecast?.isDone ?? false)
        ? null
        : () => _routeTo(goal, more: true),
    meet: meet,
    mark: mark,
  );

  /// "Meet here" for a place with a name of its own.
  Widget? _meetButton(RouteGoal goal) {
    final MapPoint(:at, :label) = goal.points.first;
    return _services.group.view.value.inGroup
        ? MeetButton(at: at, label: () => label, quiet: true)
        : null;
  }

  /// The same where a name may have to be typed.
  Widget? _meetAnywhere(GeoPoint at) => _services.group.view.value.inGroup
      ? OutlinedButton(
          onPressed: () {
            Navigator.pop(context);
            unawaited(showSkiSheet<void>(context, (_) => MeetHereSheet(at: at, me: _ownPosition)));
          },
          child: FittedBox(child: Text(S.meetHere)),
        )
      : null;

  /// Marks what [work] is about until that is done.
  Future<void> _marked(Future<void> Function() work, {List<GeoPoint>? line, GeoPoint? at}) async {
    final marks = ++_marks;
    setState(() {
      _highlight = [?line];
      _ringed = null;
      _spot = at;
    });
    await work();
    // Something else is marked by now.
    if (!mounted || marks != _marks) return;
    setState(() {
      _unmark();
      _spot = null;
    });
  }

  /// Uses a tap for the route that is being made.
  Future<void> _pick(RouteGoal goal) => _marked(() async {
    final picker = _route.picker;
    final before = picker.made;
    final problem = await picker.pick(goal);
    if (!mounted) return;
    if (problem != null) return showMessage(context, problem);
    if (picker.picking == null && !identical(picker.made, before)) {
      _showRoute();
      _tellChangedMine();
    }
  }, at: goal.points.first.at);

  /// Makes a route to [goal], or lengthens the one that is shown.
  Future<void> _routeTo(RouteGoal goal, {bool more = false}) async {
    if (!more) await askHardestPiste(context);
    if (!mounted) return;
    final book = _services.routes.book, picker = _route.picker;
    final before = book.value.following, replaces = _route.route != null;
    final wasGroups = replaces && !_route.isOwn;
    final problem = await (more ? picker.add(goal) : picker.routeTo(goal));
    if (!mounted) return;
    if (problem != null) return showMessage(context, problem);
    // It asks where to start.
    if (picker.picking != null) return;
    _showRoute();
    if (replaces) {
      Future<void> undo() => _services.routes.update(book.value.follow(before));
      wasGroups
          ? tellChangedMine(context, _route, undo: undo)
          : showMessage(context, more ? RouteS.added : RouteS.replaced, undo: undo);
    }
  }

  /// Whoever changes the group's route by tapping has to know that the others
  /// do not see it.
  void _tellChangedMine() {
    if (!_hadGroups || !_route.isOwn) return;
    final before = _ownBefore, routes = _services.routes;
    _hadGroups = false;
    tellChangedMine(context, _route, undo: () => routes.update(routes.book.value.follow(before)));
  }

  /// All of the route that was just made.
  void _showRoute() {
    _touch();
    final parts = _route.picker.made!.parts;
    _map.fit([for (final part in parts) ...part.line], padding: _mapPadding());
  }

  /// While taps make a route nothing else moves the map or covers it.
  void _onPicker() {
    final picks = _route.picker.picking != null;
    if (picks == _picks) return;
    _picks = picks;
    if (!picks) {
      _settling = true;
      unawaited(_settle(null));
      return _tellChangedMine();
    }
    _hadGroups = _route.route != null && !_route.isOwn;
    _ownBefore = _services.routes.book.value.following;
    if (_followed != null) {
      _follow(null);
    } else {
      _settling = true;
      unawaited(_settle(null));
    }
  }

  /// What one more stop is added to.
  void _showRouteAhead() {
    final track = _route.track;
    if (_route.picker.picking != Picking.stop || track == null) return;
    _touch();
    _map.fit(track.lineFrom(_route.forecast?.metres ?? 0), padding: _mapPadding());
  }

  /// Shows on the map what was looked for, and what there is to know about it.
  Future<void> _search() async {
    final find = await Navigator.push<Find>(
      context,
      MaterialPageRoute(
        builder: (_) => SearchPage(me: _ownPosition, center: _center),
      ),
    );
    if (find == null || !mounted) return;
    if (_picks) return _pick(_foundGoal(find));
    _leaveMap();
    final at = find.at;
    final lines = at == null ? find.lines : [_ringAround(at)];
    if (!_isOnPicture(find)) unawaited(_showNormalMap());
    // It stays marked until the next tap, so that it can still be found without the sheet.
    setState(() {
      _highlight = lines;
      _ringed = at;
    });
    final sheet = switch (find) {
      Find(:final place?) => _placeSheet(place),
      Find(:final own?) => _ownSheet(own),
      Find(:final lift?) => _liftSheet(lift),
      _ => PisteSheet(
        piste: find.piste!,
        find: find,
        actions: _actions(RouteGoal.pisteStart(findTitle(find), find.sections)),
      ),
    };
    await _showSheet(sheet, (padding) {
      _map.fit([for (final line in lines) ...line], padding: padding);
    });
  }

  RouteGoal _foundGoal(Find find) => switch (find) {
    Find(:final place?) => RouteGoal.place(place),
    Find(:final own?) => _ownGoal(own),
    Find(:final lift?) => RouteGoal.lift(lift),
    _ => RouteGoal.pisteStart(findTitle(find), find.sections),
  };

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

  Future<void> _onLongPress(GeoPoint? at, double reachM) async {
    if (at == null) return showMessage(context, S.pisteMapHold);
    // A route is thin, and whoever holds it wants nothing else.
    if (_route.isAt(at, reachM * 1.6)) {
      await askToRemoveRoute(context, _route);
      return;
    }
    final own = _services.routes.book.value.places
        .where((p) => distanceM(p.at, at) < reachM)
        .firstOrNull;
    if (own != null) return _onTap(MapHit(own: own));
    final label = _nameOf(at) ?? sentTexts.spot;
    final goal = RouteGoal.spot(at, label);
    if (_route.picker.picking != null) return _pick(goal);
    await _marked(
      () => _showSheet(
        SpotSheet(
          title: goal.name,
          icon: Icons.place_rounded,
          at: at,
          me: _ownPosition,
          actions: _actions(
            goal,
            meet: _meetAnywhere(at),
            mark: (
              label: RouteS.savePlace,
              icon: ownPlaceIcon,
              onPressed: () => _savePlace(at, label),
            ),
          ),
        ),
        (padding) => _map.keepInView(at, padding: padding),
      ),
      at: at,
    );
  }

  /// What people call the place, in English for the others.
  String? _nameOf(GeoPoint at) => placeName(
    _services.mapData.view.value.map,
    at,
    (piste) => pisteTitle(piste, texts: sentTexts),
    top: sentTexts.liftTop,
    bottom: sentTexts.liftBottom,
  );

  /// Only once the map is near enough to show them, as it takes a moment.
  Future<void> _loadJunctions() async {
    final map = _services.mapData.view.value.map;
    final near = (_map.camera.value?.zoom ?? 0) >= junctionsMinZoom || _pisteMode.on;
    if (!near || identical(map, _junctionsOf)) return;
    _junctionsOf = map;
    final tools = await RouteTools.of(_services);
    if (mounted && identical(map, _junctionsOf)) {
      setState(() => _junctions = tools.router.mapJunctions);
    }
  }

  List<Junction> _shownJunctions = const [];
  (List<Junction>, SkiMap)? _shownOf;

  /// Without those that are only about pistes taken off the map.
  List<Junction> _junctionsOn(SkiMap shown) {
    final of = (_junctions, shown);
    if (of == _shownOf) return _shownJunctions;
    _shownOf = of;
    return _shownJunctions = [
      for (final junction in _junctions)
        if ([
              for (final piste in junction.pistes)
                if (shown.pisteById.containsKey(piste.id)) piste,
            ]
            case final pistes when pistes.length > 1)
          pistes.length == junction.pistes.length ? junction : Junction(junction.at, pistes),
    ];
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
    final meet = currentMeet(_services.group.view.value.group, uiNow());
    if (meet == null) return;
    _leaveMap();
    _map.moveTo(meet.geo);
    unawaited(_overThePanel(MeetPointSheet(me: _ownPosition, actions: _actions(_meetGoal(meet)))));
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

  /// Room for the numbers on top, the panel at rest and the buttons on both sides.
  EdgeInsets _mapPadding() {
    final buttons = _behindButtons;
    return EdgeInsets.fromLTRB(
      MapButton.smallest + 40,
      _topRoom + 40,
      40 + buttons.right,
      _height * _rest + 40 + buttons.bottom,
    );
  }

  EdgeInsets get _behindButtons => MapButtons.covers(_buttonRoom, _buttons.length);

  double get _buttonRoom => _roomAbove(_rest);

  double _roomAbove(double share) => _height * (1 - share) - _topRoom - 14;

  /// What the numbers on top, the panel at rest and the buttons leave free.
  EdgeInsets _freePart() => EdgeInsets.fromLTRB(0, _topRoom, 70, _height * _rest);

  /// About what the numbers on top need.
  static const _headerRoom = 120.0;

  /// The band is only there while taps make a route.
  double _bandHeight = 0;
  double get _topRoom => _headerRoom + _bandHeight;

  double _height = 0;

  /// While the map is being tapped on, the panel leaves it all but the buttons.
  double get _rest => _low || _picks ? _lowShare : _middleShare;

  double get _lowShare => math.min(_shareOf(_lowHeight), _middleShare - 0.01);

  double get _middleShare => _shareOf(_middleHeight);

  /// On a low screen the panel leaves enough of the map for two buttons.
  double _shareOf(double height) =>
      (height / _height).clamp(0.1, (1 - (_headerRoom + 170) / _height).clamp(0.2, 0.55));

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
      _services.routes.book,
      _track,
      _route,
      _pisteMode,
      widget.issues,
    ]),
    builder: (context, _) {
      final live = _services.recorder.live.value;
      final view = _services.group.view.value;
      final mapData = _services.mapData.view.value;
      final meet = currentMeet(view.group, uiNow());
      _mergeLines();
      final shown = context.shownMap(mapData.map);
      final followed = _followedMember;
      final forecast = followed == null || followed.help != null
          ? null
          : forecastOf(followed, _services.mapData);
      MapScene scene({required List<TrackLine> track, required GeoPoint? me}) => MapScene(
        skiMap: shown,
        junctions: _junctionsOn(shown),
        spots: [..._route.goals, ?_spot],
        ownPlaces: _services.routes.book.value.places,
        coloring: _coloring,
        steepness: settings.steepness,
        hardest: context.hardestShown,
        track: track,
        me: me,
        meColor: settings.color,
        meet: meet?.geo,
        meetLabel: meet == null ? '' : meetTitle(meet.label),
        highlight: _highlight.isNotEmpty
            ? _highlight
            : [if (forecast != null && forecast.ahead.isNotEmpty) forecast.ahead],
        marked: _ringed,
      );
      final picture = _pisteMode.on ? _pisteMode.view.picture : null;
      // My own track would cover the numbers of the pistes.
      final pictureScene = picture == null
          ? null
          : _pisteMode.sceneOf(scene(track: _route.lines, me: _pisteMode.me), mapData.map);
      return PopScope(
        canPop: !TickerMode.valuesOf(context).enabled,
        onPopInvokedWithResult: (popped, _) {
          // Behind another tab this is none of the map's business.
          if (popped || !TickerMode.valuesOf(context).enabled) return;
          if (_route.picker.picking != null) return _route.picker.done();
          followed == null ? widget.onBack() : _follow(null);
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: SkiMapView(
                keepsDrags: true,
                controller: _map,
                initialFit: _initialFit,
                people: _people,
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
                  people: _people,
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
                HeightReporter(
                  onHeight: (height) => setState(() => _bandHeight = height),
                  child: const PickBand(),
                ),
                // Losing the day cannot wait, the rest comes back after the last tap.
                if (!_picks || live.saveFailed) RecordingNotes(issues: widget.issues, live: live),
                Expanded(child: _aboveThePanel(context, mapData, pictureScene)),
              ],
            ),
            Listener(
              onPointerDown: (_) => _finger = true,
              onPointerUp: (_) => _onFingerGone(),
              onPointerCancel: (_) => _onFingerGone(),
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (start) {
                  if (start.dragDetails != null) {
                    _settling = false;
                    _byHand = true;
                  }
                  return false;
                },
                child: TogetherPanel(
                  controller: _panel,
                  low: _lowShare,
                  middle: _middleShare,
                  rest: _rest,
                  onHeights: _onPanelHeights,
                  onRaise: _raisePanel,
                  issues: widget.issues,
                  onStart: _onStart,
                  me: _ownPosition,
                  followed: followed,
                  onFollow: _follow,
                  onMeet: _openMeet,
                ),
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

  List<({IconData icon, String label, VoidCallback onPressed})> get _buttons => [
    (icon: Icons.search_rounded, label: S.search, onPressed: _search),
    if (_pisteMode.on)
      (icon: Icons.map_outlined, label: S.normalMap, onPressed: _switchMap)
    else ...[
      (icon: Icons.layers_outlined, label: S.layers, onPressed: _chooseLayers),
      if (_pisteMode.view.here != null)
        (icon: Icons.landscape_outlined, label: S.pisteMap, onPressed: _switchMap),
    ],
    if (_services.group.view.value.others.isNotEmpty)
      (icon: Icons.groups_outlined, label: S.fitAll, onPressed: _fitAll),
    (icon: Icons.my_location_rounded, label: S.locateMe, onPressed: _locate),
  ];

  MapCredits get _mapCredits => MapCredits(
    S.attribution,
    onTap: () =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AboutPage())),
  );

  MapCredits? get _pisteMapCredits {
    final owner = _pisteMode.view.here?.source?.owner;
    return owner == null
        ? null
        : MapCredits(S.pisteMapCredits(owner), onTap: () => PisteMapSheet.open(context));
  }

  /// Until here buttons and map credits ride on the panel, then they give way.
  static const _buttonsUpTo = 0.55;

  Widget _aboveThePanel(BuildContext context, MapDataView mapData, PictureScene? picture) =>
      LayoutBuilder(
        builder: (context, box) => ValueListenableBuilder(
          valueListenable: _covered,
          builder: (context, covered, _) {
            final share = covered ?? _rest;
            final hidden = share > _buttonsUpTo + 0.01 || _sheets > 0;
            return Stack(
              children: [
                // Apart from the others: always in the same place, and not hit by accident.
                Positioned(
                  left: 14,
                  top: 10,
                  child: MapButton(
                    icon: Icons.sos_rounded,
                    label: S.helpTitle,
                    onPressed: () => openHelp(context),
                    size: MapButton.smallest,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: MapButton.smallest + 14),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SearchSign(isSlow: _route.picker.isSlow),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: math.min(share, _buttonsUpTo) * _height,
                  child: IgnorePointer(
                    ignoring: hidden,
                    child: AnimatedOpacity(
                      opacity: hidden ? 0 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: MapButtons(
                        height: _roomAbove(math.min(share, _middleShare)),
                        note: picture == null
                            ? _mapNote(mapData)
                            : pisteMapNote(
                                _pisteMode.view,
                                picture,
                                _pisteMode.missing(_people.value.people, mapData.map),
                              ),
                        credits: picture == null ? _mapCredits : _pisteMapCredits,
                        buttons: _buttons,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
}

/// Whether the ski map is current.
String? _mapNote(MapDataView mapData) => switch (mapData.status) {
  MapDataStatus.loading when mapData.map.isEmpty => S.mapLoading,
  MapDataStatus.offline => mapData.map.isEmpty ? S.mapMissing : S.mapOffline,
  _ => null,
};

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
