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

  /// The reason recording cannot start at all, if any.
  Future<RecordingIssue?> blocker() async {
    if (!await Permission.locationWhenInUse.isGranted) return RecordingIssue.locationPermission;
    if (!await Geolocator.isLocationServiceEnabled()) return RecordingIssue.locationServiceOff;
    return null;
  }

  Future<List<RecordingIssue>> check() async {
    final location = await Permission.locationWhenInUse.isGranted;
    return [
      if (!location) RecordingIssue.locationPermission,
      if (location && await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced)
        RecordingIssue.preciseLocation,
      if (!await Geolocator.isLocationServiceEnabled()) RecordingIssue.locationServiceOff,
      if (Platform.isAndroid) ...[
        if (!await Permission.notification.isGranted) RecordingIssue.notificationPermission,
        if (!await Permission.ignoreBatteryOptimizations.isGranted)
          RecordingIssue.batteryOptimization,
      ],
      // Only makes sense, and can only be asked for, after the first one.
      if (location && !await Permission.locationAlways.isGranted) RecordingIssue.backgroundLocation,
    ];
  }

  Future<void> fix(RecordingIssue issue) async {
    switch (issue) {
      case RecordingIssue.locationPermission:
        await _request(Permission.locationWhenInUse);
      case RecordingIssue.preciseLocation:
        // With only the rough location granted, this shows the dialog that
        // offers the precise one.
        final answered = await _byPerson(Geolocator.requestPermission);
        if (!answered && await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced) {
          await _inSettings(openAppSettings);
        }
      case RecordingIssue.locationServiceOff:
        await _inSettings(Geolocator.openLocationSettings);
      case RecordingIssue.notificationPermission:
        await _request(Permission.notification, settings: _notificationSettings);
      case RecordingIssue.batteryOptimization:
        await Permission.ignoreBatteryOptimizations.request();
      case RecordingIssue.backgroundLocation:
        await _request(Permission.locationAlways);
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
    final answered = await _byPerson(permission.request);
    if (!answered && !await permission.isGranted) await _inSettings(settings);
  }

  /// Whether there was a dialog that somebody answered.
  Future<bool> _byPerson(Future<Object?> Function() request) async {
    final before = DateTime.now();
    await request();
    return DateTime.now().difference(before) > const Duration(milliseconds: 500);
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
