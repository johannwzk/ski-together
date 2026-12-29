import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

const line = [GeoPoint(45, 0, 1500), GeoPoint(45.01, 0, 1800)]; // 1.1 km

Lift lift({LiftType type = LiftType.gondola, int? durationS}) =>
    Lift(id: 'l', type: type, line: line, durationS: durationS);

void main() {
  test('without any ride the type or the map decides', () {
    final typical = estimateLiftRide(lift());
    expect(typical.seconds, inInclusiveRange(200, 330));
    expect((typical.fromMapData, typical.fromSamples, typical.samples), (false, false, 0));
    expect(estimateLiftRide(lift(type: LiftType.tBar)).seconds, greaterThan(typical.seconds));

    final mapped = estimateLiftRide(lift(durationS: 360));
    expect((mapped.seconds, mapped.fromMapData), (360, true));
    // Too fast for a chairlift: 1.15 km along the slope at 5 m/s, and the stations.
    final chair = estimateLiftRide(lift(type: LiftType.chairLift, durationS: 180));
    expect(chair.seconds, closeTo(246, 4));
    expect(chair.fromMapData, isTrue);
    // Someone typed minutes instead of seconds.
    expect(estimateLiftRide(lift(durationS: 6)).fromMapData, isFalse);
  });

  test('real rides take over', () {
    final own = estimateLiftRide(lift(durationS: 360), ownSeconds: [300, 302, 298, 1200, 5, 301]);
    expect(own.seconds, closeTo(303, 12));
    expect((own.fromSamples, own.samples), (true, 4));
    final group = estimateLiftRide(
      lift(durationS: 360),
      group: const LiftTime(liftId: 'l', medianS: 280, count: 30),
    );
    expect(group.seconds, closeTo(284, 3));
    final one = estimateLiftRide(lift(durationS: 360), ownSeconds: [600]);
    expect(one.seconds, inExclusiveRange(360, 600));
  });

  test('the time since boarding tells who rides down', () {
    final gondola = Lift(id: 'g', type: LiftType.gondola, line: line, twoWay: true);
    bool down(double lat, int? since, {Lift? on}) => ridesDown(
      on ?? gondola,
      GeoPoint(lat, 0),
      since == null ? null : Duration(seconds: since),
      rideSeconds: 400,
    );
    expect(down(45.0025, 310), isTrue, reason: 'most of the time has passed, near the bottom');
    expect(down(45.0025, 105), isFalse, reason: 'just left the bottom');
    expect(down(45.005, 200), isFalse, reason: 'could be either');
    expect(down(45.0025, null), isFalse);
    expect(down(45.0025, 310, on: lift()), isFalse, reason: 'nobody rides a one-way lift down');
  });

  test('progress on the way up', () {
    final now = DateTime.utc(2026, 1, 10, 9);
    final half = liftProgress(lift(), const GeoPoint(45.005, 0.0002), now, rideSeconds: 300)!;
    expect(half.fraction, closeTo(0.5, 0.01));
    expect(half.topAt.difference(now).inSeconds, closeTo(150, 3));
    expect(liftProgress(lift(), const GeoPoint(45.005, 0.01), now, rideSeconds: 300), isNull);
  });
}
