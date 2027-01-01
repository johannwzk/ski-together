import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/together/person_motion.dart';
import 'package:skitogether/ui/together/ride_speed.dart';

/// So many metres up the line, or beside it.
GeoPoint up(double metres, {double besideM = 0}) =>
    GeoPoint(47 + metres / 111195, 10 + besideM / 75834);

List<GeoPoint> line(double fromM, [double toM = 1000]) => [
  up(fromM),
  for (var m = (fromM ~/ 100 + 1) * 100.0; m < toM; m += 100) up(m),
  up(toM),
];

double metres(GeoPoint at) => (at.lat - 47) * 111195;

void main() {
  late PersonMotion motion;
  setUp(() => motion = PersonMotion());

  /// A new position at [fromM], with somebody at [atM] since. Gives the way, to go on with it.
  List<GeoPoint> ride(
    double fromM, {
    double? atM,
    double speed = 5,
    bool onLift = true,
    List<GeoPoint>? way,
  }) {
    final on = way ?? line(fromM);
    final at = atM ?? fromM;
    motion.toward(up(at), way: on, ahead: line(at), speed: speed, onLift: onLift);
    return on;
  }

  /// Where the marker is from picture to picture, while the truth goes on with 5 m/s.
  List<double> watch(
    List<GeoPoint> way,
    double fromM, {
    int pictures = 20,
    double speed = 5,
    bool onLift = true,
  }) {
    final seen = <double>[];
    var at = fromM;
    for (var i = 0; i < pictures; i++) {
      at += speed / 10;
      motion.pass(0.1);
      ride(0, atM: at, way: way, speed: speed, onLift: onLift);
      seen.add(metres(motion.at));
    }
    return seen;
  }

  List<double> steps(List<double> seen) => [
    for (var i = 1; i < seen.length; i++) seen[i] - seen[i - 1],
  ];

  test('goes along the line without news', () {
    final way = ride(100);
    final seen = watch(way, 100);
    expect(seen.last, closeTo(110, 0.1));
    expect(steps(seen), everyElement(closeTo(0.5, 0.05)));
    expect(motion.pace, 5);
  });

  test('catches up within about a second when news is ahead', () {
    ride(100);
    final way = ride(140);
    expect(metres(motion.at), closeTo(100, 0.1), reason: 'no jump');
    final seen = watch(way, 140);
    expect(steps(seen), everyElement(greaterThan(0)));
    expect(seen[9], closeTo(145, 2));
    expect(seen.last, closeTo(150, 0.1));
  });

  test('a lift never runs backwards, it is waited for', () {
    ride(140);
    final way = ride(120);
    final seen = watch(way, 120, pictures: 100);
    expect(seen.first, closeTo(140.2, 0.1));
    expect(steps(seen), everyElement(greaterThan(0.1)));
    expect(seen.last, closeTo(170, 0.1));
    // It stands still: so does the marker, farther up than it should be.
    motion = PersonMotion();
    ride(140, speed: 0);
    ride(120, speed: 0);
    motion.pass(5);
    expect(metres(motion.at), closeTo(140, 0.1));
    expect(motion.pace, 0);
  });

  test('who stands on a piste is shown there', () {
    ride(140, onLift: false);
    final way = ride(120, onLift: false, speed: 0);
    expect(motion.pace, greaterThan(0));
    watch(way, 120, speed: 0, onLift: false);
    expect(metres(motion.at), closeTo(120, 2));
  });

  test('beside the line the marker glides', () {
    motion.toward(up(100, besideM: 40));
    motion.toward(up(100));
    expect(distanceM(motion.at, up(100)), closeTo(40, 1));
    final left = <double>[];
    for (var i = 0; i < 15; i++) {
      motion.pass(0.1);
      left.add(distanceM(motion.at, up(100)));
    }
    expect(left[2], inInclusiveRange(10, 20));
    expect(left.last, 0);
    expect(motion.pace, 0);
  });

  test('nobody flies across the map', () {
    ride(100);
    ride(700);
    expect(motion.before, up(100));
    expect(motion.opacity, 0);
    expect(metres(motion.at), closeTo(700, 0.1));
    motion.pass(0.3);
    expect(motion.opacity, closeTo(0.5, 0.01));
    motion.pass(0.4);
    expect((motion.before, motion.opacity), (null, 1));
  });

  test('back on screen everybody is in place', () {
    ride(100);
    motion.toward(up(140), smoothly: false);
    expect(motion.at, up(140));
    expect(motion.pace, 0);
  });

  test('once nothing can be said any more they are where they were last seen', () {
    final way = ride(100);
    motion.toward(up(100), way: way, smoothly: false);
    expect(motion.at, up(100));
    expect(motion.behind, isEmpty);
  });

  test('a new guess for the same news does not jump either', () {
    final way = ride(100);
    ride(100, atM: 180, way: way);
    expect(metres(motion.at), closeTo(100, 0.1));
    expect(watch(way, 180).last, closeTo(190, 0.1));
  });

  test('the way since the last news ends at the marker', () {
    final way = ride(150);
    ride(150, atM: 175, way: way);
    ride(150, atM: 240, way: way);
    motion.pass(5);
    expect([for (final p in motion.behind) metres(p).round()], [150, 200, 240]);
  });

  group('a ride', () {
    final lift = Lift(id: 'l', type: LiftType.gondola, line: line(0, 2000));
    final map = SkiMap(pistes: const [], lifts: [lift], areas: const []);
    final start = DateTime.utc(2026, 1, 10, 10);
    const usual = LiftRideEstimate(
      seconds: 400,
      fromMapData: false,
      fromSamples: false,
      samples: 0,
    );
    LivePosition at(int seconds, double metres, {String? on = 'l'}) {
      final p = up(metres);
      return LivePosition(
        lat: p.lat,
        lon: p.lon,
        time: start.add(Duration(seconds: seconds)),
        activity: Activity(
          kind: on == null ? ActivityKind.run : ActivityKind.lift,
          featureId: on,
          since: start,
        ),
      );
    }

    test('tells how fast the lift is today', () {
      final speeds = RideSpeeds();
      int seconds() => speeds.estimate('lena', lift, usual).seconds;
      speeds.see('lena', at(0, 100), map);
      expect(seconds(), 400);
      // Usually 5 m/s, now 2.5.
      for (var i = 1; i <= 8; i++) {
        speeds.see('lena', at(i * 10, 100 + i * 25), map);
      }
      expect(seconds(), closeTo(667, 15));
      // A stop says nothing about the speed.
      final before = seconds();
      speeds.see('lena', at(140, 302), map);
      expect(seconds(), before);
      for (var i = 1; i <= 20; i++) {
        speeds.see('lena', at(140 + i * 10, 302 + i * 25), map);
      }
      expect(seconds(), closeTo(755, 15));
      expect(speeds.estimate('lena', lift, usual).fromSamples, isTrue);
      expect(speeds.estimate('jonas', lift, usual), usual);
      // On the next ride the lift may be another one.
      speeds.see('lena', at(700, 1000, on: null), map);
      expect(seconds(), 400);
    });

    test('a position told twice counts once', () {
      final speeds = RideSpeeds();
      for (var i = 0; i < 5; i++) {
        speeds.see('lena', at(0, 100), map);
        speeds.see('lena', at(10, 150), map);
      }
      speeds.see('lena', at(20, 200), map);
      expect(speeds.estimate('lena', lift, usual).seconds, 400);
    });
  });
}
