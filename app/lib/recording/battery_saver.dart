import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'recorder.dart';

/// Knows when the phone's battery saver keeps the GPS from working in a pocket, and
/// has that said once each time it is switched on (`BatterySaver.kt`).
class BatterySaver {
  BatterySaver({
    required this.db,
    required this.recorder,
    required this.onShow,
    required this.onClear,
  });

  final AppDb db;
  final Recorder recorder;
  final void Function() onShow;
  final void Function() onClear;

  static const _channel = EventChannel('skitogether/batterySaver');

  /// The session it was said in. Kept, because Android may start the recorder again.
  static const _toldKey = 'batterySaver.told';

  /// A phone may do more than it says: silent for that long in the middle of a ride.
  static const _silentSeconds = 60;

  StreamSubscription<Object?>? _states;
  bool _on = false;

  /// Whether the GPS stops, or has most likely stopped, until it is switched off.
  bool get stopsGps => _stops;
  bool _stops = false;

  // Only Android has it, and recording must not depend on it.
  void listen() => _states = _channel.receiveBroadcastStream().listen(
    (state) => onState('$state'),
    onError: (Object _) {},
  );

  void onState(String state) {
    _on = state != 'off';
    if (state == 'stops') _stops = true;
    if (_on) return;
    _stops = false;
    if (db.getJson(_toldKey) == null) return;
    db.putJson(_toldKey, null);
    onClear();
  }

  /// To be called once a second while positions are needed.
  void tick() {
    if (!_on || recorder.status == RecorderStatus.paused) return;
    _stops = _stops || _silentOnTheMove;
    final session = recorder.session?.id ?? 'help';
    if (!_stops || db.getJson(_toldKey) == session) return;
    db.putJson(_toldKey, session);
    onShow();
  }

  /// In a hut the GPS is silent too, but nobody rides into one.
  bool get _silentOnTheMove =>
      (recorder.lastAge ?? 0) >= _silentSeconds &&
      switch (recorder.activity.kind) {
        ActivityKind.lift || ActivityKind.run => true,
        ActivityKind.rest || ActivityKind.unknown => false,
      };

  void dispose() => unawaited(_states?.cancel());
}
