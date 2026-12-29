import 'dart:io';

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
      if (location && !await Permission.locationAlways.isGranted)
        RecordingIssue.backgroundLocation,
    ];
  }

  Future<void> fix(RecordingIssue issue) async {
    switch (issue) {
      case RecordingIssue.locationPermission:
        await _request(Permission.locationWhenInUse);
      case RecordingIssue.preciseLocation:
        // With only the rough location granted, this shows the dialog that
        // offers the precise one.
        await Geolocator.requestPermission();
        if (await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced) {
          await openAppSettings();
        }
      case RecordingIssue.locationServiceOff:
        await Geolocator.openLocationSettings();
      case RecordingIssue.notificationPermission:
        await _request(Permission.notification);
      case RecordingIssue.batteryOptimization:
        await Permission.ignoreBatteryOptimizations.request();
      case RecordingIssue.backgroundLocation:
        await _request(Permission.locationAlways);
    }
  }

  /// The system stops showing its dialog after two refusals.
  Future<void> _request(Permission permission) async {
    final before = DateTime.now();
    final status = await permission.request();
    final answeredByPerson = DateTime.now().difference(before) > const Duration(milliseconds: 500);
    if (status.isPermanentlyDenied && !answeredByPerson) await openAppSettings();
  }
}
