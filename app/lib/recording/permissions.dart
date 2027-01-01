import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_api.dart';

/// Asks the system what stands in the way of a reliable recording.
class RecordingPermissions {
  const RecordingPermissions();

  /// The rough location alone counts too. [Permission.locationWhenInUse] is only granted
  /// with the precise one.
  Future<bool> _location() async => switch (await Geolocator.checkPermission()) {
    LocationPermission.whileInUse || LocationPermission.always => true,
    _ => false,
  };

  /// The reason recording cannot start at all, if any.
  Future<RecordingIssue?> blocker() async {
    if (!await _location()) return RecordingIssue.locationPermission;
    if (!await Geolocator.isLocationServiceEnabled()) return RecordingIssue.locationServiceOff;
    return null;
  }

  /// The reason a running recording gets no usable positions, if it is one of these.
  Future<RecordingIssue?> noPositions() async =>
      await blocker() ??
      (await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced
          ? RecordingIssue.preciseLocation
          : null);

  Future<List<RecordingIssue>> check() async {
    final location = await _location();
    return [
      if (!location) RecordingIssue.locationPermission,
      if (location && await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced)
        RecordingIssue.preciseLocation,
      if (!await Geolocator.isLocationServiceEnabled()) RecordingIssue.locationServiceOff,
      if (Platform.isAndroid) ...[
        if (!await Permission.notification.isGranted) RecordingIssue.notificationPermission,
        if (!await Permission.ignoreBatteryOptimizations.isGranted)
          RecordingIssue.batteryOptimization,
        if (await _channel.invokeMethod<String>('batterySaverState') == 'stops')
          RecordingIssue.batterySaver,
      ],
      // Only makes sense, and can only be asked for, after the first one.
      if (location && !await Permission.locationAlways.isGranted) RecordingIssue.backgroundLocation,
    ];
  }

  Future<void> fix(RecordingIssue issue) async {
    switch (issue) {
      // With only the rough location granted, Android's dialog offers the precise one.
      case RecordingIssue.locationPermission || RecordingIssue.preciseLocation:
        await _request(Permission.locationWhenInUse);
      case RecordingIssue.locationServiceOff:
        await _inSettings(Geolocator.openLocationSettings);
      case RecordingIssue.notificationPermission:
        await _request(Permission.notification, settings: _notificationSettings);
      case RecordingIssue.batteryOptimization:
        await Permission.ignoreBatteryOptimizations.request();
      case RecordingIssue.backgroundLocation:
        await _request(Permission.locationAlways);
      case RecordingIssue.batterySaver:
        await _inSettings(() async => await _channel.invokeMethod<bool>('batterySaver') == true);
    }
  }

  static const _channel = MethodChannel('skitogether/settings');

  Future<bool> _notificationSettings() async =>
      await _channel.invokeMethod<bool>('notifications') == true || await openAppSettings();

  /// The system stops showing its dialog after two refusals, and before Android 13
  /// it has none for notifications. Then only its settings are left.
  Future<void> _request(
    Permission permission, {
    Future<bool> Function() settings = openAppSettings,
  }) async {
    final refusedOnce = await permission.shouldShowRequestRationale;
    final asked = Stopwatch()..start();
    await permission.request();
    asked.stop();
    if (await permission.isGranted) return;
    // A refusal changes this, the first one as well as the second.
    if (await permission.shouldShowRequestRationale != refusedOnce) return;
    // Nobody reads and answers a dialog that fast; a slow phone needs a while to show none.
    // For the location all the time Android always says that it can ask again, and now and
    // then its question closes by itself. A dialog that was there before is known: less time.
    if (asked.elapsed < Duration(seconds: refusedOnce ? 1 : 2)) await _inSettings(settings);
  }

  /// Opens a page of the phone's settings and waits until somebody comes back,
  /// so that the next question does not cover it.
  Future<void> _inSettings(Future<bool> Function() open) async {
    final left = Completer<void>();
    final back = Completer<void>();
    final lifecycle = AppLifecycleListener(
      onInactive: () => left.isCompleted ? null : left.complete(),
      onResume: () => left.isCompleted && !back.isCompleted ? back.complete() : null,
    );
    try {
      if (!await open()) return;
      await left.future.timeout(const Duration(seconds: 3));
      await back.future;
    } on TimeoutException {
      // Nothing covered the app.
    } finally {
      lifecycle.dispose();
    }
  }
}
