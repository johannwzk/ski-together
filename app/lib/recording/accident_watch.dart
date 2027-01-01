import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'recorder.dart';

/// Notices when somebody who was riding has had a hard knock and has not moved since, so
/// that the group can look after them. It is a guess: most falls end well, and a phone may
/// take a knock without one. So nothing rings and nobody is asked, and it is over as soon
/// as they move on.
class AccidentWatch {
  AccidentWatch({required this.recorder, required this.sharing});

  final Recorder recorder;

  /// Whether a group gets my position. Else nobody is there to be told.
  final bool Function() sharing;

  /// How many milliseconds ago each hard knock was (`Knocks.kt`).
  static const _channel = EventChannel('skitogether/knocks');

  /// To come to rest after the knock, and to get up again as after most falls.
  static const _slideSeconds = 10;
  static const _stillSeconds = 120;
  static const _stillM = 20;

  static const _ridingSpeed = 6.0;
  static const _movedOnM = 40;

  StreamSubscription<Object?>? _sensor;
  int _tick = 0;
  final List<int> _knocks = [];

  /// The fixes of the last minutes, by the second they came in: the clocks of the GPS and
  /// of the phone may differ.
  final List<(int, GeoPoint)> _fixes = [];
  TrackPoint? _seen;
  GeoPoint? _lyingAt;

  bool get possible => _lyingAt != null;

  /// To be called once a second.
  void tick() {
    _tick++;
    final on = recorder.status == RecorderStatus.recording && sharing();
    // On a lift knocks mean nothing, and during a break there is nobody to fall.
    _listen(
      on &&
          switch (recorder.activity.kind) {
            ActivityKind.run || ActivityKind.unknown => true,
            ActivityKind.lift || ActivityKind.rest => false,
          },
    );
    if (!on) return _forget();
    final last = recorder.last;
    if (last != null && !identical(last, _seen)) {
      _seen = last;
      if ((last.accuracy ?? 0) <= 50) _onFix(last.geo);
    }
    if (_knocks.firstOrNull case final knock? when _tick >= knock + _slideSeconds + _stillSeconds) {
      _knocks.removeAt(0);
      _lyingAt ??= _placeOfFall(knock);
    }
  }

  void onKnock(int millisecondsAgo) {
    final at = _tick - millisecondsAgo ~/ 1000;
    if (_knocks.isEmpty || at > _knocks.last) _knocks.add(at);
  }

  void _onFix(GeoPoint at) {
    _fixes
      ..add((_tick, at))
      ..removeWhere((f) => f.$1 < _tick - _slideSeconds - _stillSeconds - 20);
    if (_lyingAt case final place? when distanceM(place, at) > _movedOnM) _forget();
  }

  /// Where they have been since the [knock], if they were riding before it.
  GeoPoint? _placeOfFall(int knock) {
    final before = [
      for (final f in _fixes)
        if (f.$1 >= knock - 8 && f.$1 <= knock - 2) f,
    ];
    if (before.length < 2) return null;
    final seconds = before.last.$1 - before.first.$1;
    if (distanceM(before.first.$2, before.last.$2) < seconds * _ridingSpeed) return null;

    final since = [
      for (final f in _fixes)
        if (f.$1 >= knock + _slideSeconds) f.$2,
    ];
    // Without news from the GPS nobody knows whether they lie there.
    if (since.length < _stillSeconds ~/ 4) return null;
    final place = since.last;
    if (since.any((p) => distanceM(p, place) > _stillM)) return null;
    return _hasReasonToStop(place) ? null : place;
  }

  bool _hasReasonToStop(GeoPoint at) {
    final map = recorder.map;
    return map.lifts.any((l) => distanceM(l.bottom, at) < 100 || distanceM(l.top, at) < 100) ||
        map.pistes.any((p) => distanceM(p.line.last, at) < 60) ||
        map.places.any((p) => distanceM(p.point, at) < 60);
  }

  void _listen(bool on) {
    if (on == (_sensor != null)) return;
    if (!on) {
      unawaited(_sensor!.cancel());
      _sensor = null;
      return;
    }
    // Not every phone has the sensor, and recording must not depend on it.
    _sensor = _channel.receiveBroadcastStream().listen(
      (ago) => onKnock(ago! as int),
      onError: (Object _) {},
    );
  }

  void _forget() {
    _lyingAt = null;
    _knocks.clear();
    _fixes.clear();
  }

  void dispose() => _listen(false);
}
