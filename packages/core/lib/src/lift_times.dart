import 'dart:math' as math;

import 'geo.dart';
import 'protocol.dart';
import 'ski_map.dart';
import 'track_math.dart';

/// How long a lift ride takes, and how that is known.
class LiftRideEstimate {
  const LiftRideEstimate({
    required this.seconds,
    required this.fromMapData,
    required this.fromSamples,
    required this.samples,
  });

  final int seconds;
  final bool fromMapData;

  /// True when at least one real ride went into the estimate.
  final bool fromSamples;

  /// Real rides used, own and the group's.
  final int samples;
}

/// Best guess of the ride time from real rides, else the map's duration, else
/// the usual speed of the lift's type.
///
/// One ride may contain a stop of the lift, so a few rides only outweigh the
/// prior gradually. The person's own rides count double.
LiftRideEstimate estimateLiftRide(Lift lift, {List<int> ownSeconds = const [], LiftTime? group}) {
  final typical = _typicalSeconds(lift);
  bool plausible(num s) => s >= typical * 0.35 && s <= typical * 4;

  final mapped = lift.durationS;
  final fromMap = mapped != null && plausible(mapped);
  final prior = fromMap ? math.max(mapped.toDouble(), _shortestSeconds(lift)) : typical;

  final own = ownSeconds.where(plausible).map((s) => s.toDouble()).toList();
  final ownWeight = math.min(own.length, 10) * 2.0;
  final groupCount = group != null && plausible(group.medianS) ? math.max(0, group.count) : 0;
  final groupWeight = math.min(groupCount, 20).toDouble();

  final sum =
      prior +
      (medianOf(own) ?? 0) * ownWeight +
      (groupCount > 0 ? group!.medianS * groupWeight : 0);
  return LiftRideEstimate(
    seconds: (sum / (1 + ownWeight + groupWeight)).round(),
    fromMapData: fromMap,
    fromSamples: own.isNotEmpty || groupCount > 0,
    samples: own.length + groupCount,
  );
}

/// The map often has the time at full speed, without the slow stations, or
/// rounded down to minutes. Hardly any chairlift runs faster than 5 m/s.
double _shortestSeconds(Lift lift) =>
    lift.type == LiftType.chairLift ? _slopeM(lift) / 5 + _chairStationsS : 0;

const _chairStationsS = 15;

double _slopeM(Lift lift) {
  final length = lineLengthM(lift.line), rise = lift.verticalM ?? 0;
  return math.sqrt(length * length + rise * rise);
}

double _typicalSeconds(Lift lift) {
  final slope = _slopeM(lift);
  // Slow stretches in and out of the stations.
  final stations = switch (lift.type) {
    LiftType.gondola || LiftType.cableCar || LiftType.mixedLift || LiftType.funicular => 40,
    LiftType.chairLift => _chairStationsS,
    _ => 5,
  };
  return math.max(20, slope / typicalLiftSpeed(lift, slope) + stations);
}

/// Usual rope speed in m/s of a lift that is [slopeM] long.
double typicalLiftSpeed(Lift lift, double slopeM) => switch (lift.type) {
  // Six and more seats, or very long: detachable and twice as fast.
  LiftType.chairLift => switch (lift.occupancy) {
    final seats? when seats >= 6 => 5.0,
    final seats? when seats <= 3 => 2.3,
    _ => slopeM > 1400 ? 4.5 : 2.8,
  },
  LiftType.gondola || LiftType.mixedLift => 5.0,
  LiftType.cableCar => 8.0,
  LiftType.funicular || LiftType.railway => 7.0,
  LiftType.dragLift || LiftType.tBar || LiftType.jBar || LiftType.platter => 2.8,
  LiftType.ropeTow => 2.0,
  LiftType.magicCarpet => 0.7,
  LiftType.other => 3.0,
};

/// Whether someone at [at] who boarded [lift] [since] ago is on the way down.
///
/// The time tells the direction, except around the middle. False when it is not
/// known: hardly anyone rides down.
bool ridesDown(Lift lift, GeoPoint at, Duration? since, {required int rideSeconds}) {
  if (!lift.twoWay || since == null) return false;
  final place = projectOnLine(at, lift.line);
  if (place == null) return false;
  final passed = since.inMilliseconds / 1000;
  final up = place.fraction * rideSeconds, down = rideSeconds - up;
  return (passed - down).abs() < 45 && passed - up > 90;
}

/// How far someone at [at] is up the lift and when they reach the top. Null
/// when they are not near its line.
({double fraction, DateTime topAt})? liftProgress(
  Lift lift,
  GeoPoint at,
  DateTime now, {
  required int rideSeconds,
}) {
  final place = projectOnLine(at, lift.line);
  if (place == null || place.lengthM <= 0 || place.distanceM > 80) return null;
  final left = Duration(milliseconds: ((1 - place.fraction) * rideSeconds * 1000).round());
  return (fraction: place.fraction, topAt: now.add(left));
}
