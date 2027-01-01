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
  /// Long enough for a station or a tunnel.
  static const _silentSeconds = 180;

  /// Positions for that long show that the silence had another reason. A look at the phone,
  /// which also brings them back, is shorter.
  static const _workingSeconds = 120;

  StreamSubscription<Object?>? _states;
  bool _on = false;

  /// Whether the GPS stops, or has most likely stopped, until it is switched off.
  bool get stopsGps => _stops || _guessed;

  /// Android says so.
  bool _stops = false;

  /// It looks like it.
  bool _guessed = false;
  int _working = 0;

  // Only Android has it, and recording must not depend on it.
  void listen() => _states = _channel.receiveBroadcastStream().listen(
    (state) => onState('$state'),
    onError: (Object _) {},
  );

  void onState(String state) {
    _on = state != 'off';
    if (state == 'stops') _stops = true;
    if (_on) return;
    _stops = _guessed = false;
    if (db.getJson(_toldKey) == null) return;
    db.putJson(_toldKey, null);
    onClear();
  }

  /// To be called once a second while positions are needed.
  void tick() {
    if (!_on || recorder.status == RecorderStatus.paused) return;
    _guess();
    final session = recorder.session?.id ?? 'help';
    if (!stopsGps || db.getJson(_toldKey) == session) return;
    db.putJson(_toldKey, session);
    onShow();
  }

  void _guess() {
    if (_silentOnTheMove) {
      _guessed = true;
      _working = 0;
    } else if (_guessed) {
      _working = (recorder.lastAge ?? _workingSeconds) < 10 ? _working + 1 : 0;
      if (_working < _workingSeconds) return;
      _guessed = false;
      if (!_stops) onClear();
    }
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
