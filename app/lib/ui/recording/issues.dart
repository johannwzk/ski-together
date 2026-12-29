import 'package:flutter/foundation.dart';

import '../../app_api.dart';

/// Problems that endanger the recording, checked again whenever the app comes
/// back to the front, because they are fixed in the phone's settings.
class RecordingIssues extends ChangeNotifier {
  RecordingIssues(this._services);

  final AppServices _services;
  List<RecordingIssue> _all = const [];
  bool _checked = false;
  bool _postponed = false;

  /// Without these nothing useful is recorded. In the order they can be fixed.
  static const _needed = [
    RecordingIssue.locationPermission,
    RecordingIssue.preciseLocation,
    RecordingIssue.locationServiceOff,
  ];

  static const _useful = [
    RecordingIssue.notificationPermission,
    RecordingIssue.batteryOptimization,
    RecordingIssue.backgroundLocation,
  ];

  List<RecordingIssue> get all => _all;
  List<RecordingIssue> get missing => [..._needed.where(_all.contains)];
  List<RecordingIssue> get recommended => [..._useful.where(_all.contains)];

  /// Turned down with "Later": not offered again until the app starts anew.
  bool get postponed => _postponed;

  /// What the banner shows. Nobody is bothered before Start was pressed: Start
  /// asks for what it needs. While recording a warning appears, a quiet one when
  /// the phone may stop it in the pocket. Between two days there is a hint.
  RecordingIssue? get shown {
    if (_services.recorder.live.value.status != RecorderStatus.idle) {
      return missing.firstOrNull ??
          recommended.where((i) => i != RecordingIssue.notificationPermission).firstOrNull;
    }
    if (_postponed || _services.sessions.sessions.value.isEmpty) return null;
    return recommended.firstOrNull;
  }

  bool get locationAllowed => _checked && !_all.contains(RecordingIssue.locationPermission);

  Future<void> check() async {
    final found = await _services.recorder.checkIssues();
    if (_checked && listEquals(found, _all)) return;
    _checked = true;
    _all = found;
    notifyListeners();
  }

  Future<void> fix(RecordingIssue issue) async {
    await _services.recorder.fixIssue(issue);
    await check();
  }

  void postpone() {
    _postponed = true;
    notifyListeners();
  }
}
