import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../map/map_people.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import 'picture_scene.dart';

/// Whether the piste map lies on top of the normal map, and what is on it.
class PisteMode extends ChangeNotifier {
  PisteMode({required this._maps, required this._recorder, required this._map}) {
    _maps.view.addListener(_onMaps);
    _map.phone.addListener(_onPhone);
  }

  final PisteMapController _maps;
  final RecorderController _recorder;

  /// The normal map below still finds out where the phone is.
  final SkiMapController _map;

  static const _lookEvery = Duration(seconds: 3);
  static const _oldAfter = Duration(minutes: 2);

  /// A worse one could put me on the wrong piste.
  static const _accurateM = 50.0;

  bool _on = false;
  Timer? _looking;

  /// The last good places of the recording, and of the phone without one.
  TrackPoint? _recorded;
  TrackPoint? _phone;

  /// What is on the picture now.
  (TrackPoint?, bool)? _shown;

  (SkiMap, Panorama, PictureSceneMaker)? _maker;

  PisteMapView get view => _maps.view.value;
  bool get on => _on && view.picture != null;

  set on(bool on) {
    if (on == _on) return;
    _on = on;
    _looking?.cancel();
    if (on) _looking = Timer.periodic(_lookEvery, (_) => _look());
    _shown = (_fix, meIsOld);
    notifyListeners();
  }

  void _onMaps() {
    if (_on && view.picture == null) {
      on = false;
    } else {
      notifyListeners();
    }
  }

  /// Asked again, Android first says what it last knew, which can be older than what is shown.
  void _onPhone() {
    final fix = _good(_map.phone.value);
    if (fix == null) return;
    final shown = _phone?.time;
    final older = shown != null && fix.time.isBefore(shown);
    // One from the future had a wrong time, and would stay for good.
    final wrong = shown != null && shown.difference(uiNow()) > _oldAfter;
    if (!older || wrong) _phone = fix;
  }

  void _look() {
    final now = (_fix, meIsOld);
    if (now == _shown) return;
    _shown = now;
    notifyListeners();
  }

  static TrackPoint? _good(TrackPoint? fix) =>
      fix != null && (fix.accuracy ?? 0) <= _accurateM ? fix : null;

  /// The newer one of both.
  TrackPoint? get _fix {
    final last = _recorder.live.value.last;
    // Nothing is left of a day that was thrown away.
    final recorded = _recorded = last == null ? null : _good(last) ?? _recorded;
    final phone = _phone;
    if (recorded == null || phone == null) return recorded ?? phone;
    return phone.time.isAfter(recorded.time) ? phone : recorded;
  }

  GeoPoint? get me => _fix?.geo;

  bool get meIsOld {
    final fix = _fix;
    return fix != null && uiNow().difference(fix.time) > _oldAfter;
  }

  PictureSceneMaker? _makerFor(SkiMap map) {
    final panorama = view.picture?.panorama;
    if (panorama == null) return null;
    final made = _maker;
    if (made != null && identical(made.$1, map) && identical(made.$2, panorama)) return made.$3;
    final maker = PictureSceneMaker(PanoramaPlacer(panorama, map));
    _maker = (map, panorama, maker);
    return maker;
  }

  PanoramaPlacer? placerFor(SkiMap map) => _makerFor(map)?.placer;

  /// Empty on a picture that nobody has prepared yet.
  /// [map] also has the pistes that [scene] leaves out: people may be on them.
  PictureScene sceneOf(MapScene scene, SkiMap map) =>
      _makerFor(map)?.make(scene) ?? PictureScene.empty;

  /// Those who have no certain place on the picture.
  Iterable<MapPerson> missing(List<MapPerson> people, SkiMap map) =>
      people.where((p) => placerFor(map)?.place(p.at) == null);

  @override
  void dispose() {
    _looking?.cancel();
    _maps.view.removeListener(_onMaps);
    _map.phone.removeListener(_onPhone);
    super.dispose();
  }
}
