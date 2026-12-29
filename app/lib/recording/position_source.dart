import 'package:flutter/services.dart';
import 'package:ski_core/ski_core.dart';

/// Where fixes come from. Listening turns the GPS on, cancelling turns it off.
abstract class PositionSource {
  Stream<TrackPoint> fixes();
}

/// The GPS chip itself, once a second, through our own small channel
/// (`GpsChannel.kt`, `GpsChannel.swift`).
///
/// geolocator always picks Google's fused provider on Android 12 and newer. That
/// one smooths and mixes in wifi positions, which hides short stops and invents
/// jumps, so it is no basis for speed and lift detection.
class PhoneGps implements PositionSource {
  static const _channel = EventChannel('skitogether/gps');

  @override
  Stream<TrackPoint> fixes() => _channel.receiveBroadcastStream().map((event) {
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
