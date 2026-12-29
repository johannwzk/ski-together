import 'dart:async';

import 'package:flutter/services.dart';

import 'recorder.dart';

/// Notifications besides the one that shows that the recorder runs
/// (`RecorderNotices.kt`).
class RecorderNotices {
  RecorderNotices({required void Function() onContinue}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'continue') onContinue();
    });
  }

  static const _channel = MethodChannel('skitogether/notices');

  void show(RecorderNotice notice) => _call(switch (notice) {
    RecorderNotice.stillPaused => 'stillPaused',
    RecorderNotice.savedByItself => 'saved',
  });

  void clearPaused() => _call('clearPaused');

  /// Only Android has them, and recording must not depend on them.
  void _call(String method) =>
      unawaited(_channel.invokeMethod<void>(method).catchError((Object _) {}));
}
