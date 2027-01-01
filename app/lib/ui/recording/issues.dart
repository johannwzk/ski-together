import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app_api.dart';

/// Problems that endanger the recording, checked again whenever the app comes
/// back to the front, because they are fixed in the phone's settings, and when the
/// GPS comes or goes.
class RecordingIssues extends ChangeNotifier {
  RecordingIssues(this._services) {
    _live.addListener(_onLive);
  }

  final AppServices _services;
  late final _live = _services.recorder.live;
  bool _gpsOk = true;
  List<RecordingIssue> _all = const [];
  bool _checked = false;

  /// Without these nothing useful is recorded. In the order they can be fixed.
  static const _needed = [
    RecordingIssue.locationPermission,
    RecordingIssue.preciseLocation,
    RecordingIssue.locationServiceOff,
  ];

  static const _useful = [
    RecordingIssue.batterySaver,
    RecordingIssue.notificationPermission,
    RecordingIssue.batteryOptimization,
    RecordingIssue.backgroundLocation,
  ];

  /// The most important one first.
  List<RecordingIssue> get all => [...missing, ...recommended];
  List<RecordingIssue> get missing => [..._needed.where(_all.contains)];
  List<RecordingIssue> get recommended => [..._useful.where(_all.contains)];

  Set<RecordingIssue> get _refused => _services.settings.settings.value.refused;

  /// Nobody has decided about these yet, or a recording is running that is worth
  /// nothing without them. The rest was turned down and is only shown small.
  List<RecordingIssue> get urgent => [
    for (final issue in all)
      if (!_refused.contains(issue) || !canWait) issue,
  ];

  /// Whether "Later" is an answer to what is missing now.
  bool get canWait => _live.value.status == RecorderStatus.idle || missing.isEmpty;

  bool allows(RecordingIssue issue) =>
      !_all.contains(issue) &&
      // Android can only be asked for this once the app has the location.
      !(issue == RecordingIssue.backgroundLocation &&
          _all.contains(RecordingIssue.locationPermission));

  /// Whether the phone's own position is worth showing on a map. The rough one is not.
  bool get locationAllowed =>
      _checked &&
      allows(RecordingIssue.locationPermission) &&
      allows(RecordingIssue.preciseLocation);

  /// Somebody may have switched location off while recording.
  void _onLive() {
    final live = _live.value;
    if (live.status != RecorderStatus.recording || live.gpsOk == _gpsOk) return;
    _gpsOk = live.gpsOk;
    unawaited(check());
  }

  @override
  void dispose() {
    _live.removeListener(_onLive);
    super.dispose();
  }

  Future<void> check() async {
    final found = await _services.recorder.checkIssues();
    if (_checked && listEquals(found, _all)) return;
    _checked = true;
    _all = found;
    // Whatever was allowed after all counts again if it is ever taken away.
    if (_refused.any(allows)) await _refuse({..._refused.where((i) => !allows(i))});
    notifyListeners();
  }

  Future<void> fix(RecordingIssue issue) async {
    await _services.recorder.fixIssue(issue);
    await check();
  }

  /// "Later": from now on one small line is enough for what is missing today.
  Future<void> refuse() async {
    await _refuse({...RecordingIssue.values.where((i) => !allows(i))});
    notifyListeners();
  }

  Future<void> _refuse(Set<RecordingIssue> issues) {
    final store = _services.settings;
    return store.update(store.settings.value.copyWith(refused: issues));
  }
}
