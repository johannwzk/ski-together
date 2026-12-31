import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../services.dart';
import '../strings.dart';
import 'friend_status.dart';

/// Where I am, for a page with times for me. My last place may be old: recording is paused,
/// or the GPS is silent in a hut. Then the page asks the phone for a short time, which
/// leaves the recorder alone. Until it knows, and if it does not, the last place counts.
///
/// The map may be still on its way too, as when a notice starts the app.
mixin MyPlace<T extends StatefulWidget> on State<T> {
  /// The last place that was recorded.
  GeoPoint? get me;

  /// I am somewhere else than the times are for, or the map is another one.
  void askAgain();

  static const _patience = Duration(seconds: 20);

  /// Indoors it is hardly better, and enough for minutes on skis.
  static const _goodM = 100;

  /// Closer than this the times stay the same.
  static const _samePlaceM = 80;

  StreamSubscription<TrackPoint>? _fixes;
  Timer? _enough;
  DateTime? _lookedAt;
  TrackPoint? _found;

  TrackPoint? get _recorded => context.services.recorder.live.value.last;

  /// Unless the recorder has a newer one by now.
  TrackPoint? get _newer {
    final found = _found, last = _recorded;
    return found != null && last != null && found.time.isAfter(last.time) ? found : null;
  }

  GeoPoint? get myPlace => _newer?.geo ?? me;

  /// When the phone found [myPlace]; null when it was recorded.
  DateTime? get foundAt => _newer?.time;

  ValueListenable<MapDataView>? _mapData;
  late SkiMap _map;

  /// No lift is known yet, so there would seem to be no way to anywhere.
  late bool mapComing;

  void _readMap() {
    final view = _mapData!.value;
    _map = view.map;
    mapComing = _map.isEmpty && view.status != .ready && view.status != .offline;
  }

  void _onMap() {
    final map = _map, coming = mapComing;
    _readMap();
    if (!identical(map, _map) || coming != mapComing) askAgain();
  }

  static bool _isOld(DateTime time) => uiNow().difference(time) > oldAfter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mapData == null) {
      _mapData = context.services.mapData.view..addListener(_onMap);
      _readMap();
    }
    lookIfOld();
  }

  @override
  void dispose() {
    _mapData?.removeListener(_onMap);
    _stop();
    super.dispose();
  }

  void _stop() {
    _enough?.cancel();
    unawaited(_fixes?.cancel());
  }

  void lookIfOld() {
    final last = _newer ?? _recorded, looked = _lookedAt;
    if (last == null || !_isOld(last.time) || (looked != null && !_isOld(looked))) return;
    _lookedAt = uiNow();
    _stop();
    _enough = Timer(_patience, _stop);
    _fixes = context.services.recorder.locate().listen(_onFix);
  }

  void _onFix(TrackPoint fix) {
    if (_isOld(fix.time) || (fix.accuracy ?? 0) > _goodM) return;
    _stop();
    final before = myPlace;
    setState(() => _found = fix);
    if (before == null || distanceM(before, fix.geo) > _samePlaceM) askAgain();
  }

  /// How old my place is, while it is old. The line stays once a newer one is found, so that
  /// nothing jumps away from under the finger.
  Widget myAge(BuildContext context) {
    final last = _newer ?? _recorded;
    final old = last != null && _isOld(last.time);
    if (!old && _lookedAt == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        old ? S.myPlaceOld(context.fmt.ago(last.time)) : '',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
