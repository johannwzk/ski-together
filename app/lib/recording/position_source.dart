import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ski_core/ski_core.dart';

/// Where fixes come from. Listening turns the GPS on, cancelling turns it off.
abstract class PositionSource {
  Stream<TrackPoint> fixes();

  static PositionSource forPlatform() => Platform.isAndroid ? AndroidGps() : GeolocatorSource();
}

/// The GPS chip itself, once a second, through our own small channel
/// (`GpsChannel.kt`).
///
/// geolocator always picks Google's fused provider on Android 12 and newer. That
/// one smooths and mixes in wifi positions, which hides short stops and invents
/// jumps, so it is no basis for speed and lift detection.
class AndroidGps implements PositionSource {
  static const _channel = EventChannel('skitogether/gps');

  /// Where Android thinks the phone is: quicker and also indoors, but no basis for a day.
  /// One for all screens, since a channel only serves whoever listened last.
  static final Stream<TrackPoint> fused = _from('fused');

  @override
  Stream<TrackPoint> fixes() => _from(null);

  static Stream<TrackPoint> _from(String? provider) =>
      _channel.receiveBroadcastStream(provider).map((event) {
        final m = (event as Map).cast<String, Object?>();
        double? d(String key) => (m[key] as num?)?.toDouble();
        return TrackPoint(
          time: DateTime.fromMillisecondsSinceEpoch(m['t']! as int, isUtc: true),
          lat: d('lat')!,
          lon: d('lon')!,
          ele: d('ele'),
          speed: d('v'),
          accuracy: d('acc'),
        );
      });
}

class GeolocatorSource implements PositionSource {
  @override
  Stream<TrackPoint> fixes() => Geolocator.getPositionStream(
    locationSettings: AppleSettings(
      accuracy: LocationAccuracy.best,
      activityType: ActivityType.fitness,
      allowBackgroundLocationUpdates: true,
      showBackgroundLocationIndicator: true,
    ),
  ).map(_point);
}

/// For a screen while nothing is recorded: the last place the phone knows, then
/// where it is now. Only here Google's provider is right, since it is quicker.
Stream<TrackPoint> phonePosition() async* {
  if (await Geolocator.getLastKnownPosition() case final last?) yield _point(last);
  final android = Platform.isAndroid ? (await DeviceInfoPlugin().androidInfo).version.sdkInt : null;
  if (android != null && android >= 34) {
    // geolocator gets the height above sea level from the messages of the GPS chip. Stopping
    // to listen to them can block Android's location service, and the app with it. From
    // Android 14 on it is known without them.
    yield* AndroidGps.fused;
    return;
  }
  yield* Geolocator.getPositionStream(
    locationSettings: android != null
        ? AndroidSettings(
            // Asked through Google's services, geolocator opens a dialog over the emergency
            // numbers when "Location Accuracy" is off. Android itself has the fused provider
            // only since version 12; before, only the GPS would be left, silent indoors.
            forceLocationManager: android >= 31,
            accuracy: LocationAccuracy.best,
            intervalDuration: const Duration(seconds: 2),
            useMSLAltitude: true,
          )
        : AppleSettings(accuracy: LocationAccuracy.best),
  ).map(_point);
}

TrackPoint _point(Position p) => TrackPoint(
  time: p.timestamp.toUtc(),
  lat: p.latitude,
  lon: p.longitude,
  ele: p.altitudeAccuracy > 0 ? p.altitude : null,
  speed: p.speed >= 0 && p.speedAccuracy >= 0 ? p.speed : null,
  accuracy: p.accuracy,
);
