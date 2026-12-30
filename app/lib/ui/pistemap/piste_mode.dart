import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import 'picture_scene.dart';

/// Whether the piste map lies on top of the normal map, and what is on it.
class PisteMode extends ChangeNotifier {
  PisteMode({required this._maps, required this._recorder, required this._map}) {
    _maps.view.addListener(_onMaps);
  }

  final PisteMapController _maps;
  final RecorderController _recorder;

  /// The normal map below still knows where the phone is.
  final SkiMapController _map;

  static const _askEvery = Duration(seconds: 3);
  static const _oldAfter = Duration(minutes: 2);

  /// A worse one could put me on the wrong piste.
  static const _accurateM = 50.0;

  bool _on = false;
  Timer? _asking;
  bool _disposed = false;

  /// Where the phone was without a recording, and since when it has said so.
  GeoPoint? _phoneAt;
  DateTime? _phoneSince;

  /// The last good fix of the recording.
  TrackPoint? _fix;

  (SkiMap, Panorama, PictureSceneMaker)? _maker;

  PisteMapView get view => _maps.view.value;
  bool get on => _on && view.picture != null;

  set on(bool on) {
    if (on == _on) return;
    _on = on;
    _asking?.cancel();
    _phoneAt = null;
    if (on) {
      _asking = Timer.periodic(_askEvery, (_) => _ask());
      _ask();
    }
    notifyListeners();
  }

  void _onMaps() {
    if (_on && view.picture == null) {
      on = false;
    } else {
      notifyListeners();
    }
  }

  Future<void> _ask() async {
    if (_recorded != null) return;
    final at = await _map.myLocation();
    if (_disposed || !_on || at == null) return;
    final wasOld = meIsOld;
    if (at != _phoneAt) {
      _phoneAt = at;
      _phoneSince = uiNow();
    } else if (wasOld == meIsOld) {
      return;
    }
    notifyListeners();
  }

  TrackPoint? get _recorded {
    final last = _recorder.live.value.last;
    if (last != null && (last.accuracy ?? 0) <= _accurateM) _fix = last;
    final fix = _fix;
    if (last == null || fix == null) return null;
    return uiNow().difference(fix.time) < _oldAfter || _phoneAt == null ? fix : null;
  }

  GeoPoint? get me => _recorded?.geo ?? _phoneAt;

  bool get meIsOld {
    final since = _recorded?.time ?? _phoneSince;
    return since != null && uiNow().difference(since) > _oldAfter;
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

  @override
  void dispose() {
    _disposed = true;
    _asking?.cancel();
    _maps.view.removeListener(_onMaps);
    super.dispose();
  }
}
