import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'api.dart';
import 'dom.dart';
import 'help.dart';
import 'map.dart';
import 'menu.dart';
import 'panel.dart';
import 'scene.dart';
import 'share.dart';
import 'status.dart';

const _mapData = 'https://johannwzk.github.io/ski-together/cells/';

/// How far around a place its lifts and pistes are loaded, in metres.
const _around = 6000.0;

/// What the map needs before it can start: MapLibre itself and the style.
typedef Parts = ({String base, Map<String, Object?> styles});

Future<Parts> loadParts(String base) async {
  final loaded = Completer<void>();
  web.document.head!.append(
    web.HTMLScriptElement()
      ..src = '${base}maplibre-gl.js'
      ..addEventListener('load', ((web.Event _) => loaded.complete()).toJS)
      ..addEventListener(
        'error',
        ((web.Event _) => loaded.completeError(const ApiFailure(0, 'offline'))).toJS,
      ),
  );
  final styles = loadJson('${base}map_style.json');
  await Future.wait([loaded.future, styles]);
  return (base: base, styles: (await styles)! as Map<String, Object?>);
}

/// The page once somebody has joined: map, list, and what keeps them up to date.
class Follower {
  Follower({
    required this.code,
    required this.ownId,
    required this.token,
    required this.parts,
    required this.onEnd,
  });

  final String code;
  final String ownId;
  final String token;
  final Future<Parts> parts;

  /// The group is over for us; with a reason when it was not our wish.
  final void Function(String? why) onEnd;

  late final _panel = Panel(
    onPerson: _toggle,
    onMeet: _showMeet,
    onRoute: _showRoute,
    onShare: () => _sharing.toggle(),
    onMenu: () => _menu.open(),
    onInvite: () => _menu.invite(),
    onMoved: (height) => _root.style.setProperty('--up', '${height}px'),
  );
  late final _sharing = Sharing(token: token, onChanged: _draw, onFirstSent: _ask);
  bool _checked = false;
  late final _menu = Menu(
    // The code in the address of this page stops working when somebody is taken out.
    link: () => '${web.window.location.origin}/j/${_group?.inviteCode ?? code}',
    onLeave: _leave,
  );
  late final _help = HelpCard(
    onPerson: (id) {
      if (id != _following) _toggle(id);
    },
    onMyWay: _comeAlong,
  );
  late final _above = el('div', className: 'above', children: [_help.root, _notice, _chip]);

  /// Calls for help that the map has gone to by itself.
  final _shownCalls = <String>{};
  final _notice = el('p', className: 'notice')..setAttribute('role', 'status');
  final _followed = el('span');
  late final _chip = el(
    'button',
    className: 'chip',
    children: [_followed, icon(closeIcon)],
    onClick: () => _toggle(null),
  );
  late final web.HTMLElement _root = el(
    'div',
    className: 'follow',
    children: [
      el('div')..id = 'map',
      _above,
      el('p', className: 'credits', text: '© OpenStreetMap, OpenMapTiles, OpenSkiMap'),
      el(
        'button',
        className: 'round everybody',
        children: [icon(everybodyIcon)],
        onClick: _showEverybody,
      )..setAttribute('aria-label', t.showEverybody),
      _panel.root,
      _menu.root,
    ],
  );

  FriendMap? _map;
  GroupState? _group;
  List<FriendView> _friends = const [];
  String? _following;
  SkiMap _ski = SkiMap.empty();
  final _cells = <String, SkiMap>{};
  bool _placed = false, _over = false, _asking = false, _loading = false, _broken = false;
  int _failures = 0;
  Timer? _next, _second;

  /// Until then the map is on its way to the one to follow.
  DateTime _arriving = DateTime(0);

  /// Whether it has come close enough since. After that its reader may zoom as they like.
  bool _arrived = true;
  (DateTime?, bool)? _drawnRoute;
  var _route = (lines: const <List<GeoPoint>>[], places: const <GeoPoint>[]);

  void start(GroupState? group) {
    web.document.body!.append(_root);
    show(_notice, false);
    show(_chip, false);
    if (group != null) _show(group);
    unawaited(_startMap());
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        _wake();
        if (!_over) _sharing.wake();
      }).toJS,
    );
    web.window.addEventListener('online', ((web.Event _) => _wake()).toJS);
    _wake();
  }

  Future<void> _startMap() async {
    try {
      final (:base, :styles) = await parts;
      _map = FriendMap(
        base,
        styles,
        onPerson: (id) {
          if (id != _following) _toggle(id);
        },
        onDragged: () => _toggle(null),
      );
      _map!.ski = _ski;
      if (_group case final group?) _show(group);
    } catch (_) {
      // The list says where everybody is, also without a map.
      _root.classList.add('no-map');
      _panel.pull(Pull.full);
    }
  }

  // Staying up to date, only while somebody looks.

  void _wake() {
    _next?.cancel();
    _second?.cancel();
    if (_over || web.document.hidden) return;
    _second = Timer.periodic(const Duration(seconds: 1), (_) => _draw());
    unawaited(_ask());
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    try {
      final group = GroupState.fromJson(await callServer('GET', '/api/group', token: token));
      if (_over) return;
      _failures = 0;
      _broken = false;
      _show(group);
    } on ApiFailure catch (e) {
      if (_over) return;
      if (e.status == 401 || e.status == 404) {
        _end(t.outOfGroup);
        return;
      }
      _failures++;
      _broken = false;
    } catch (e) {
      // An old browser may lack something, which waiting for a connection does not mend.
      logError(e);
      if (_over) return;
      _failures++;
      _broken = true;
    } finally {
      _asking = false;
    }
    setText(_notice, _broken ? t.didNotWork : t.noConnection);
    show(_notice, _broken || _failures > 1);
    _next?.cancel();
    if (web.document.hidden) return;
    _next = Timer(Duration(seconds: math.min(30, 5 << math.min(_failures, 3))), _ask);
  }

  void _show(GroupState group) {
    // Sharing ends with the page, so a place left from before goes when it is opened again.
    if (!_checked) {
      _checked = true;
      if (_own(group)?.position != null) unawaited(_sharing.stop());
    }
    _group = group;
    web.document.title = group.name;
    _draw();
    unawaited(_loadCells(group));
  }

  /// Everything that moves with time. Calls for help come first, and each part on its own:
  /// an error in the list or on the map must never hide a call.
  void _draw() {
    final group = _group;
    if (group == null || _over) return;
    final now = serverNow();
    var callers = const <FriendView>[];
    _part(() {
      callers = callersIn(t, group, ownId, now);
      _help.update(group, ownId, _sharing.position, callers, now);
    });
    _part(() {
      _friends = viewsOf(
        t,
        [
          for (final m in group.members)
            if (m.id != ownId && !onlyWatches(m, now)) m,
        ],
        _ski,
        now,
      );
      if (_friends.every((f) => f.member.id != _following)) _following = null;
    });
    _part(
      () => _panel.sharing(
        on: _sharing.on,
        seen: isSeen(_own(group), now),
        trouble: _sharing.trouble,
      ),
    );
    _drawList();
    _part(_drawChip);
    if (_map case final map?) {
      _part(() => _drawMap(map, group, callers, now));
      _part(() => _drawRoute(map, group.routeToday(now)));
    }
  }

  void _part(void Function() draw) {
    try {
      draw();
    } catch (e) {
      logError(e);
    }
  }

  void _drawList() => _part(() {
    if (_group case final group?) _panel.update(group, ownId, _friends, _following);
  });

  void _drawMap(FriendMap map, GroupState group, List<FriendView> callers, DateTime now) {
    map
      ..friends = [..._friends, ?_ownView(group)]
      ..meet = group.meetToday(now);
    for (final f in callers) {
      if (f.at != null && _shownCalls.add(f.member.help!.id) && f.member.id != _following) {
        _toggle(f.member.id);
        break;
      }
    }
    if (_following != null) {
      final arrived = now.isAfter(_arriving);
      if (_followedAt case final at? when arrived) {
        // A slow phone may not have drawn a single step of the way yet.
        final there = _arrived || map.isClose;
        map.moveTo(at, _covered, closer: !there, ms: there ? 1000 : 0);
        _arrived = true;
      }
    } else if (!_placed) {
      _showEverybody(first: true);
    }
  }

  /// This phone on the map, while it is shared.
  FriendView? _ownView(GroupState group) {
    final at = _sharing.position?.geo, own = _own(group);
    if (at == null || own == null) return null;
    return FriendView(member: own, status: '', at: at, label: t.you);
  }

  Member? _own(GroupState group) => group.members.where((m) => m.id == ownId).firstOrNull;

  /// Finding the way takes a moment, so it is done once, when the map along it is there.
  void _drawRoute(FriendMap map, SharedRoute? route) {
    final cells = {
      for (final s in route?.stops ?? const <RouteStop>[])
        ...mapCellsAround(s.geo, radiusM: _around),
    };
    final known = cells.every(_cells.containsKey);
    if (_drawnRoute case (final setAt, final wasKnown)
        when setAt == route?.setAt && wasKnown == known) {
      return;
    }
    _drawnRoute = (route?.setAt, known);
    _route = route == null || !known
        ? (lines: const [], places: const [])
        : drawRoute(route, mergeSkiMaps([for (final c in cells) _cells[c]!]));
    map.setRoute(_route.lines, _route.places);
  }

  /// Lifts and pistes around everybody, each cell once. What failed is asked for again
  /// with the next positions.
  Future<void> _loadCells(GroupState group) async {
    if (_loading) return;
    final places = [
      for (final m in group.members) ?m.position?.geo,
      ?group.meetToday(serverNow())?.geo,
      for (final s in group.routeToday(serverNow())?.stops ?? const <RouteStop>[]) s.geo,
    ];
    final missing = {for (final p in places) ...mapCellsAround(p, radiusM: _around)}
        .difference(_cells.keys.toSet());
    if (missing.isEmpty) return;
    _loading = true;
    await Future.wait([
      for (final key in missing)
        () async {
          try {
            final json = await loadJson('$_mapData$key.json');
            _cells[key] = json == null ? SkiMap.empty() : decodeSkiMap((json as Map).cast());
          } catch (_) {
            // The next round tries again.
          }
        }(),
    ]);
    _loading = false;
    if (_over) return;
    _ski = mergeSkiMaps(_cells.values);
    _map?.ski = _ski;
    _draw();
  }

  /// Says to the group that the reader is on the way to whoever needs help.
  Future<String?> _comeAlong() async {
    try {
      final group = await callServer(
        'PUT',
        '/api/me/message',
        body: {'kind': MessageKind.onMyWay.name},
        token: token,
      );
      if (!_over) _show(GroupState.fromJson(group));
      return null;
    } on ApiFailure catch (e) {
      return t.failure(e.code);
    }
  }

  // Looking at somebody or something.

  Covered get _covered {
    final help = _help.root;
    if (!_help.visible) return coveredBy(_panel);
    // The same words as in style.css, where the call for help moves to the side.
    return web.window.matchMedia('(max-width: 799px) and (max-height: 480px)').matches
        ? coveredBy(_panel, left: (_above.offsetLeft + help.offsetWidth).toDouble())
        : coveredBy(_panel, above: (_above.offsetTop + help.offsetHeight).toDouble());
  }

  GeoPoint? get _followedAt {
    for (final f in _friends) {
      if (f.member.id == _following) return f.at;
    }
    return null;
  }

  void _toggle(String? id) {
    if (id == null && _following == null) return;
    _following = id == _following ? null : id;
    if (_followedAt case final at?) {
      _drawList();
      _panel.pull(Pull.low);
      _placed = true;
      _arriving = serverNow().add(const Duration(milliseconds: 900));
      _arrived = false;
      _map?.moveTo(at, _covered, closer: true, ms: 800);
    } else {
      _following = null;
    }
    _drawList();
    _drawChip();
  }

  void _drawChip() {
    final name = [
      for (final f in _friends)
        // The call for help already says who it is.
        if (f.member.id == _following && f.member.help == null) f.member.name,
    ];
    show(_chip, name.isNotEmpty);
    if (name.isNotEmpty) setText(_followed, t.following(name.first));
  }

  void _showEverybody({bool first = false}) {
    final points = [for (final f in _friends) ?f.at, ?_sharing.position?.geo];
    if (points.isEmpty) points.addAll([?_group?.meetToday(serverNow())?.geo]);
    if (points.isEmpty) return;
    _toggle(null);
    _placed = true;
    if (!first) _panel.pull(Pull.low);
    _map?.fit(first ? crowd(points) : points, _covered);
  }

  void _showMeet() {
    final meet = _group?.meetToday(serverNow());
    if (meet == null) return;
    _toggle(null);
    _placed = true;
    _panel.pull(Pull.low);
    _map?.moveTo(meet.geo, _covered, closer: true);
  }

  void _showRoute() {
    final route = _group?.routeToday(serverNow());
    if (route == null) return;
    _toggle(null);
    _placed = true;
    _panel.pull(Pull.low);
    _map?.fit([for (final s in route.stops) s.geo, for (final l in _route.lines) ...l], _covered);
  }

  // Going.

  Future<void> _leave() async {
    try {
      await callServer('POST', '/api/leave', token: token);
    } on ApiFailure catch (e) {
      if (e.status != 401) rethrow;
    }
    _end(null);
  }

  void _end(String? why) {
    _over = true;
    _sharing.close();
    _next?.cancel();
    _second?.cancel();
    _root.remove();
    onEnd(why);
  }
}

/// Whether the page was opened from the home screen.
bool get fromHomeScreen =>
    web.window.matchMedia('(display-mode: standalone)').matches ||
    web.window.navigator.getProperty<JSAny?>('standalone'.toJS).dartify() == true;
