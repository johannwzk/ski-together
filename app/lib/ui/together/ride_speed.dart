import 'package:ski_core/ski_core.dart';

/// Learns how fast the lifts run that friends are on right now, from their positions of this
/// very ride. Lifts run slower on some days, and some are never as fast as others of their
/// kind.
class RideSpeeds {
  final _rides = <String, _Ride>{};

  /// To be called with every position. Those known already cost nothing.
  void see(String member, LivePosition position, SkiMap map) {
    final activity = position.activity;
    final lift = activity?.kind == ActivityKind.lift ? map.liftById[activity!.featureId] : null;
    if (lift == null) {
      _rides.remove(member);
      return;
    }
    final ride = _rides[member];
    if (ride != null && ride.lift.id == lift.id && ride.since == activity!.since) {
      ride.add(position);
    } else {
      _rides[member] = _Ride(lift, activity!.since)..add(position);
    }
  }

  /// [usual] for the [lift] the [member] is on, corrected by what has been seen of the ride.
  LiftRideEstimate estimate(String member, Lift lift, LiftRideEstimate usual) {
    final ride = _rides[member];
    if (ride == null || ride.lift.id != lift.id || ride.metres < 30) return usual;
    final seconds = ride.lengthM / (ride.metres / ride.seconds);
    // Something else than riding up the whole time.
    if (seconds < usual.seconds * 0.4 || seconds > usual.seconds * 2.5) return usual;
    // Positions are some metres off, which matters less the farther they have come.
    final trust = ride.metres / (ride.metres + (usual.samples >= 3 ? 300 : 100));
    final sure = ride.metres > 200;
    return LiftRideEstimate(
      seconds: (usual.seconds + (seconds - usual.seconds) * trust).round(),
      fromMapData: usual.fromMapData,
      fromSamples: usual.fromSamples || sure,
      // So that it counts more than the speed of one moment.
      samples: sure && usual.samples < 3 ? 3 : usual.samples,
    );
  }
}

/// What has been seen of a ride, without the time the lift stood still.
class _Ride {
  _Ride(this.lift, this.since);

  final Lift lift;
  final DateTime? since;
  double lengthM = 0;
  double metres = 0;
  double seconds = 0;

  LivePosition? _last;
  double _alongM = 0;

  void add(LivePosition position) {
    final last = _last;
    if (last != null && !position.time.isAfter(last.time)) return;
    final place = projectOnLine(position.geo, lift.line);
    if (place == null || place.distanceM > 80) return;
    if (last != null) {
      final passed = position.time.difference(last.time).inMilliseconds / 1000;
      final ridden = (place.alongM - _alongM).abs();
      if (ridden / passed >= 0.5) {
        metres += ridden;
        seconds += passed;
      }
    }
    lengthM = place.lengthM;
    _alongM = place.alongM;
    _last = position;
  }
}
