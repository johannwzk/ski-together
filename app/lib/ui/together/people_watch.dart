import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../format.dart';
import '../map/map_people.dart';
import '../map/ski_map_view.dart';
import '../strings.dart';
import 'friend_status.dart';
import 'person_motion.dart';

/// Everybody as the maps show them: where they probably are, on their way from one place to
/// the next as smoothly as can be seen.
class PeopleWatch extends ValueNotifier<MapPeople> {
  PeopleWatch(this._services, this._map) : super(MapPeople.nobody) {
    _changes.addListener(refresh);
    refresh();
  }

  /// A marker moves on as soon as that is to be seen: about one pixel of the phone.
  static const _stepPx = 0.4;

  /// More pictures look no smoother, and less than one a second looks like standing still.
  static const _least = 0.07, _most = 1.0;

  /// Nobody to be seen moves, but the map may be moved to where they are.
  static const _unseen = 2.0;

  /// Nobody skis faster than that for long.
  static const _fastest = 25.0;

  final AppServices _services;
  final SkiMapController _map;
  final _marks = <String, _Mark>{};
  Timer? _timer;
  double _interval = 0;

  late final _changes = Listenable.merge([
    _services.group.view,
    _services.mapData.view,
    _services.recorder.live,
    _map.phone,
  ]);

  /// The friend who was tapped on, shown on top.
  String? get followed => _followed;
  String? _followed;
  set followed(String? id) {
    if (id == _followed) return;
    _followed = id;
    refresh();
  }

  /// Whether anybody can see the map. If not, nobody has to be moved. To be followed by a
  /// [refresh], which puts everybody in place at once.
  bool get awake => _awake;
  bool _awake = false;
  set awake(bool value) {
    if (value == _awake) return;
    _awake = value;
    _inPlace = false;
    _timer?.cancel();
  }

  /// Everybody was shown where they are, and can move on from there.
  bool _inPlace = false;

  /// Also to be called from time to time, as places grow old by themselves.
  void refresh() => _show(0);

  void _show(double seconds) {
    for (final mark in _marks.values) {
      mark.motion.pass(seconds);
    }
    final people = _people();
    final ids = {for (final p in people) p.id};
    _marks.removeWhere((id, _) => !ids.contains(id));
    value = MapPeople(people: people, me: _me);
    _inPlace = _awake;
    _goOn();
  }

  void _goOn() {
    var next = double.infinity;
    for (final _Mark(:motion) in _marks.values) {
      if (motion.pace == 0) continue;
      final scale = _map.pixelsPerMetre(motion.at);
      final seconds = scale == null
          ? _unseen
          : (_stepPx / (motion.pace * scale)).clamp(_least, _most);
      next = math.min(next, seconds);
    }
    // Whatever else calls for a new picture must not put off the next step again and again.
    if (_timer?.isActive ?? false) {
      if (_awake && next >= _interval) return;
      _timer!.cancel();
    }
    if (!_awake || next.isInfinite) return;
    _interval = next;
    _timer = Timer(Duration(milliseconds: (next * 1000).round()), () => _show(next));
  }

  GeoPoint? get _me {
    final live = _services.recorder.live.value;
    final recorded = live.last?.geo;
    return live.status == RecorderStatus.idle ? _map.phone.value?.geo ?? recorded : recorded;
  }

  /// The last one is drawn on top: who needs help, and whoever is followed.
  List<MapPerson> _people() {
    final view = _services.group.view.value, others = view.others;
    bool isShown(Member m) => m.help == null && !m.paused && m.position != null;
    final shown = [
      for (final m in others)
        if (isShown(m) && m.id != _followed) _person(m, urgent: isInNeed(m, view.group)),
    ]..sort((a, b) => _rank(a) - _rank(b));
    return [
      ...shown,
      for (final m in others)
        if (helpPlace(m)?.geo case final at?) _inNeed(m, at),
      for (final m in others)
        if (isShown(m) && m.id == _followed) _person(m, urgent: isInNeed(m, view.group)),
    ];
  }

  int _rank(MapPerson person) => person.urgent
      ? 2
      : person.old
      ? 0
      : 1;

  Fmt get _fmt => Fmt(_services.settings.settings.value.units);
  _Mark _markOf(Member m) => _marks[m.id] ??= _Mark();

  MapPerson _person(Member m, {required bool urgent}) {
    final p = m.position!, forecast = forecastOf(m, _services.mapData)!;
    final mark = _markOf(m);
    final left = forecast.arrival?.difference(uiNow()).inMilliseconds ?? 0;
    final moves = switch (forecast.state) {
      ForecastState.live || ForecastState.estimated => left > 0,
      _ => false,
    };
    final speed = moves ? lineLengthM(forecast.ahead) / (left / 1000) : 0.0;
    mark.motion.toward(
      forecast.point,
      way: mark.wayOf(
        p,
        _services.mapData.view.value.map,
        () => forecastOf(m, _services.mapData, at: p.time)!.ahead,
      ),
      ahead: forecast.ahead,
      speed: math.min(speed, _fastest),
      onLift: forecast.lift != null,
      smoothly: _inPlace,
    );

    final guessed = isGuess(forecast) && distanceM(p.geo, mark.motion.at) >= 30;
    final old = !guessed && isOld(p);
    final ago = guessed || old ? _fmt.ago(p.time) : null;
    return MapPerson(
      id: m.id,
      name: m.name,
      color: m.color,
      leads: m.admin,
      at: mark.motion.at,
      old: old,
      guessed: guessed,
      urgent: urgent,
      watched: m.id == _followed,
      note: old ? ago : null,
      trail: guessed ? [p.geo, ...mark.motion.behind.skip(1)] : const [],
      seen: guessed ? ago : null,
      opacity: mark.motion.opacity,
      before: mark.motion.before,
    );
  }

  MapPerson _inNeed(Member m, GeoPoint at) {
    final motion = _markOf(m).motion..toward(at, smoothly: _inPlace);
    return MapPerson(
      id: m.id,
      name: m.name,
      color: m.color,
      leads: m.admin,
      at: motion.at,
      urgent: true,
      note: S.noticeHelp(m.name),
      opacity: motion.opacity,
      before: motion.before,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _changes.removeListener(refresh);
    super.dispose();
  }
}

/// One person on the map, and the way they have been on since their last news.
class _Mark {
  final motion = PersonMotion();
  LivePosition? _news;
  SkiMap? _skiMap;
  List<GeoPoint> _way = const [];

  List<GeoPoint> wayOf(LivePosition news, SkiMap skiMap, List<GeoPoint> Function() find) {
    if (_news?.time == news.time && _news?.geo == news.geo && identical(_skiMap, skiMap)) {
      return _way;
    }
    _news = news;
    _skiMap = skiMap;
    return _way = find();
  }
}
