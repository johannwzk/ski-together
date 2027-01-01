import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../format.dart';
import '../map/map_people.dart';
import '../strings.dart';
import 'friend_status.dart';

/// Everybody as the maps show them.
class PeopleWatch extends ValueNotifier<MapPeople> {
  PeopleWatch(this._services, {this.phone}) : super(MapPeople.nobody) {
    _changes.addListener(refresh);
    refresh();
  }

  final AppServices _services;

  /// Where the phone is while nothing is recorded.
  final ValueListenable<TrackPoint?>? phone;

  late final _changes = Listenable.merge([
    _services.group.view,
    _services.mapData.view,
    _services.recorder.live,
    phone,
  ]);

  /// The friend who was tapped on, shown on top and also where they probably are.
  String? get followed => _followed;
  String? _followed;
  set followed(String? id) {
    if (id == _followed) return;
    _followed = id;
    refresh();
  }

  /// Also to be called from time to time, as places grow old by themselves.
  void refresh() => value = MapPeople(people: _people(), me: _me);

  GeoPoint? get _me {
    final live = _services.recorder.live.value;
    final recorded = live.last?.geo;
    return live.status == RecorderStatus.idle ? phone?.value?.geo ?? recorded : recorded;
  }

  /// The last one is drawn on top: who needs help, and whoever is followed.
  List<MapPerson> _people() {
    final others = _services.group.view.value.others;
    final shown = [
      for (final m in others)
        if (m.help == null && !m.paused && m.position != null && m.id != _followed) _person(m),
    ]..sort((a, b) => (a.old ? 0 : 1) - (b.old ? 0 : 1));
    return [
      ...shown,
      for (final m in others)
        if (helpPlace(m)?.geo case final at?)
          MapPerson(
            id: m.id,
            name: m.name,
            color: m.color,
            at: at,
            urgent: true,
            note: S.noticeHelp(m.name),
          ),
      for (final m in others)
        if (m.id == _followed && m.help == null) ..._watched(m),
    ];
  }

  Fmt get _fmt => Fmt(_services.settings.settings.value.units);

  MapPerson _person(Member m, {bool watched = false}) {
    final p = m.position!, old = isOld(p);
    return MapPerson(
      id: m.id,
      name: m.name,
      color: m.color,
      at: p.geo,
      old: old,
      watched: watched,
      note: old ? _fmt.ago(p.time) : null,
    );
  }

  List<MapPerson> _watched(Member m) {
    final forecast = forecastOf(m, _services.mapData);
    if (forecast == null) return const [];
    final guessed = switch (forecast.state) {
      ForecastState.estimated || ForecastState.due => true,
      _ => false,
    };
    if (!guessed || distanceM(forecast.lastPoint, forecast.point) < 30) {
      return [_person(m, watched: true)];
    }
    return [
      MapPerson(
        id: m.id,
        name: m.name,
        color: m.color,
        at: m.position!.geo,
        watched: true,
        note: _fmt.ago(m.position!.time),
      ),
      MapPerson(
        id: m.id,
        name: m.name,
        color: m.color,
        at: forecast.point,
        guessed: true,
        watched: true,
        note: S.probablyHere,
      ),
    ];
  }

  @override
  void dispose() {
    _changes.removeListener(refresh);
    super.dispose();
  }
}
