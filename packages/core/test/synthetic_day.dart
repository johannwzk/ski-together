import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// Where the simulated skier truly was, once per second.
class TrueState {
  TrueState(this.x, this.y, this.ele, this.speed);
  final double x, y, ele, speed;
}

/// Plays a day second by second: rides, runs, queues, walks, cars.
///
/// All places are made up. Directions are compass degrees.
class DayBuilder {
  DayBuilder({int seed = 1, this.ele = 1500}) : random = math.Random(seed);

  final math.Random random;
  final states = <TrueState>[];
  final truth = <({SegmentKind kind, int from, int to})>[];
  double x = 0, y = 0, ele;

  void _step(double dx, double dy, double climb) {
    x += dx;
    y += dy;
    ele += climb;
    states.add(TrueState(x, y, ele, math.sqrt(dx * dx + dy * dy)));
  }

  void _expect(SegmentKind kind, void Function() play) {
    final from = states.length;
    play();
    if (truth.isNotEmpty && truth.last.kind == kind && kind != SegmentKind.lift) {
      truth.last = (kind: kind, from: truth.last.from, to: states.length);
    } else {
      truth.add((kind: kind, from: from, to: states.length));
    }
  }

  void _straight(
    double length,
    double climb,
    double speed,
    double heading, {
    int stopAt = -1,
    int stopS = 0,
  }) {
    final n = (length / speed).round();
    final dx = math.sin(heading * math.pi / 180) * length / n;
    final dy = math.cos(heading * math.pi / 180) * length / n;
    for (var i = 0; i < n; i++) {
      if (i == stopAt) _stand(stopS);
      _step(dx, dy, climb / n);
    }
  }

  void _stand(int seconds) {
    for (var i = 0; i < seconds; i++) {
      _step(0, 0, 0);
    }
  }

  void lift(double length, double gain, {double speed = 5, double heading = 0, int stopS = 0}) =>
      _expect(SegmentKind.lift, () {
        _straight(
          length,
          gain,
          speed,
          heading,
          stopAt: stopS > 0 ? (length / speed * 0.4).round() : -1,
          stopS: stopS,
        );
      });

  /// Along a cable that bends: length, climb and heading of each part.
  void bentLift(List<(double, double, double)> legs, {double speed = 5, int stopS = 0}) =>
      _expect(SegmentKind.lift, () {
        for (final (i, (length, climb, heading)) in legs.indexed) {
          final stops = stopS > 0 && i == 1;
          _straight(length, climb, speed, heading, stopAt: stops ? 40 : -1, stopS: stopS);
        }
      });

  void rest(int seconds) => _expect(SegmentKind.rest, () => _stand(seconds));

  void walk(double length, {double heading = 90, double climb = 0}) =>
      _expect(SegmentKind.rest, () => _straight(length, climb, 1.2, heading));

  /// Shuffling forward a metre or two every few seconds.
  void queue(int seconds, {double heading = 0}) => _expect(SegmentKind.rest, () {
    for (var i = 0; i < seconds; i++) {
      final go = i % 12 < 2;
      _step(
        go ? math.sin(heading * math.pi / 180) * 0.6 : 0,
        go ? math.cos(heading * math.pi / 180) * 0.6 : 0,
        0,
      );
    }
  });

  /// Turns down the slope. Several calls in a row are one run.
  void ski(
    double length,
    double drop, {
    double speed = 9,
    double heading = 180,
    double turn = 40,
  }) => _expect(SegmentKind.run, () {
    var done = 0.0, i = 0;
    final phase = random.nextDouble() * 6;
    while (done < length) {
      final v = math.max(1.0, speed * (0.85 + 0.3 * math.sin(i / 17 + phase)));
      final a = (heading + turn * math.sin(i / 3.5 + phase)) * math.pi / 180;
      _step(math.sin(a) * v, math.cos(a) * v, -drop * v / length);
      done += v;
      i++;
    }
  });

  /// A stop that belongs to the run around it.
  void pause(int seconds) => _expect(SegmentKind.run, () => _stand(seconds));

  /// A winding road.
  void drive(double length, {double climb = 0, double speed = 18, double heading = 90}) =>
      _expect(SegmentKind.rest, () {
        final n = (length / speed).round();
        for (var i = 0; i < n; i++) {
          final a = (heading + 50 * math.sin(i / 25)) * math.pi / 180;
          _step(math.sin(a) * speed, math.cos(a) * speed, climb / n);
        }
      });

  void fly(int seconds) => _expect(SegmentKind.rest, () {
    for (var i = 0; i < seconds; i++) {
      _step(230, 20, i < seconds / 4 ? 10 : (i > seconds * 3 / 4 ? -10 : 0));
    }
  });
}

/// How a phone would have recorded the day.
enum Recorder {
  /// Our own app: every second, chip speed and barometer.
  everySecond(1, chipSpeed: true, barometer: true),

  /// The same on a phone without a barometer.
  noBarometer(1, chipSpeed: true),

  /// Imported positions only.
  positionsOnly(1),
  everyFourSeconds(4),

  /// Logs only after 10 m of movement, so breaks are gaps.
  afterTenMetres(4, minMoveM: 10);

  const Recorder(this.everyS, {this.minMoveM = 0, this.chipSpeed = false, this.barometer = false});
  final int everyS;
  final double minMoveM;
  final bool chipSpeed;
  final bool barometer;
}

final dayStart = DateTime.utc(2026, 1, 10, 8);

/// Records [day] with slowly wandering GPS errors, as real chips have.
/// [lost] are stretches in seconds without any fix.
List<TrackPoint> record(
  DayBuilder day,
  Recorder recorder, {
  int seed = 1,
  double noiseM = 3,
  double eleNoiseM = 5,
  List<(int, int)> lost = const [],
}) {
  final random = math.Random(seed);
  double gauss() =>
      math.sqrt(-2 * math.log(1 - random.nextDouble())) *
      math.cos(2 * math.pi * random.nextDouble());
  // First-order drift with the given spread and time constant.
  double drift(double v, double spread, double tau) =>
      v * (1 - 1 / tau) + gauss() * spread * math.sqrt(2 / tau);

  const mPerDeg = 111195.0;
  const lat0 = 45.0, lon0 = 0.0; // farmland, no ski area anywhere near
  final cosLat = math.cos(lat0 * math.pi / 180);
  final out = <TrackPoint>[];
  var ex = 0.0, ey = 0.0, ez = 0.0;
  double? lastX, lastY;
  for (var i = 0; i < day.states.length; i++) {
    ex = drift(ex, noiseM, 40);
    ey = drift(ey, noiseM, 40);
    ez = drift(ez, eleNoiseM, 60);
    if (i % recorder.everyS != 0) continue;
    if (lost.any((l) => i >= l.$1 && i < l.$2)) continue;
    final s = day.states[i];
    final x = s.x + ex + gauss() * 0.4, y = s.y + ey + gauss() * 0.4;
    if (lastX != null && recorder.minMoveM > 0) {
      final dx = x - lastX, dy = y - lastY!;
      if (math.sqrt(dx * dx + dy * dy) < recorder.minMoveM) continue;
    }
    lastX = x;
    lastY = y;
    final hpa = 1013.25 * math.pow(1 - s.ele / 44330, 1 / 0.190263) + gauss() * 0.03;
    out.add(
      TrackPoint(
        time: dayStart.add(Duration(seconds: i)),
        lat: lat0 + y / mPerDeg,
        lon: lon0 + x / (mPerDeg * cosLat),
        ele: s.ele + ez + gauss() * 0.5,
        speed: recorder.chipSpeed ? math.max(0, s.speed + gauss() * 0.3) : null,
        accuracy: recorder.chipSpeed ? 4 : null,
        pressure: recorder.barometer ? hpa : null,
      ),
    );
  }
  return out;
}

/// A normal day with everything that usually makes detection fail.
DayBuilder ordinaryDay({int seed = 1}) => DayBuilder(seed: seed, ele: 1000)
  ..rest(120)
  ..walk(150)
  ..queue(200)
  ..lift(1500, 780, speed: 5, heading: 10) // gondola
  ..walk(60, heading: 80)
  ..queue(90)
  ..lift(1300, 420, speed: 4, heading: 60) // a second lift right away
  ..rest(60)
  ..ski(1500, 260, speed: 11)
  ..pause(90)
  ..ski(500, 90, speed: 6)
  ..ski(400, 4, speed: 5, turn: 5) // flat traverse
  ..ski(1200, 300, speed: 14)
  ..queue(150)
  ..lift(900, 250, speed: 2.8, heading: 0, stopS: 60) // T-bar that stops once
  ..rest(25)
  ..ski(1100, 255, speed: 8)
  ..queue(100)
  ..lift(1400, 350, speed: 5, heading: 20)
  ..ski(900, 200, speed: 10)
  ..rest(2700) // lunch
  ..ski(700, 160, speed: 7)
  ..queue(60)
  ..lift(1400, 350, speed: 5, heading: 20)
  ..rest(120)
  ..ski(2500, 600, speed: 12)
  ..pause(150)
  ..ski(3000, 500, speed: 9)
  ..rest(300);

/// A long day of random pieces in a random order: transfers, breaks, stopped
/// lifts, flat stretches, now and then a bus. No [DayBuilder.truth] is
/// guaranteed to be detectable; it is meant for comparing results.
DayBuilder randomDay(int seed, {int pieces = 40}) {
  final day = DayBuilder(seed: seed)..rest(60);
  final random = day.random;
  double between(num a, num b) => a + random.nextDouble() * (b - a);
  for (var i = 0; i < pieces; i++) {
    switch (random.nextInt(9)) {
      case 0 || 1:
        final length = between(400, 2200);
        day.lift(
          length,
          length * between(0.1, 0.45),
          speed: between(2.3, 7),
          heading: between(0, 360),
          stopS: random.nextInt(4) == 0 ? between(20, 200).round() : 0,
        );
      case 2 || 3 || 4:
        final length = between(200, 2500);
        day.ski(length, length * between(0.05, 0.35), speed: between(3, 16));
      case 5:
        day.queue(between(20, 400).round());
      case 6:
        day.rest(between(10, 900).round());
      case 7:
        day.walk(between(30, 300), heading: between(0, 360));
      case 8 when random.nextInt(3) == 0:
        day.drive(between(1500, 9000), climb: between(-300, 300));
      default:
        day.pause(between(5, 200).round());
    }
  }
  return day;
}
