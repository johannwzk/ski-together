import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/recording/accident_watch.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDb db;
  late DateTime clock;
  late FakeGps gps;
  late Recorder recorder;
  late AccidentWatch watch;
  late bool sharing;
  late TrackPoint at;

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    clock = t0;
    gps = FakeGps();
    sharing = true;
    db.createSession(name: 'Day', start: t0);
    recorder = Recorder(db: db, source: gps, now: () => clock)..sync();
    watch = AccidentWatch(recorder: recorder, sharing: () => sharing);
  });

  Future<void> second([TrackPoint? p]) async {
    clock = clock.add(const Duration(seconds: 1));
    if (p != null) {
      at = TrackPoint(time: clock, lat: p.lat, lon: p.lon, ele: p.ele, speed: p.speed, accuracy: 4);
      gps.emit(at);
      await pumpEventQueue(times: 2);
    }
    recorder.tick();
    watch.tick();
  }

  Future<void> ski(int seconds) async {
    for (final p in skiRun(seconds)) {
      await second(p);
    }
  }

  /// Within the few metres by which a resting phone wanders about.
  Future<void> lie(int seconds) async {
    final place = at;
    for (var i = 0; i < seconds; i++) {
      await second(
        TrackPoint(
          time: clock,
          lat: place.lat + (i % 7) * 1e-5,
          lon: place.lon,
          ele: 2000,
          speed: 0,
        ),
      );
    }
  }

  test('a hard knock while riding, and no movement since', () async {
    await ski(60);
    watch.onKnock(0);
    await lie(100);
    expect(watch.possible, isFalse);
    await lie(40);
    expect(watch.possible, isTrue);
    await lie(600);
    expect(watch.possible, isTrue);
  });

  test('it is over as soon as they ride on', () async {
    await ski(60);
    watch.onKnock(3000);
    await lie(140);
    expect(watch.possible, isTrue);
    await ski(30);
    expect(watch.possible, isFalse);
    await lie(300);
    expect(watch.possible, isFalse);
  });

  test('a stop without a knock is none, and neither is a knock without a stop', () async {
    await ski(60);
    await lie(200);
    expect(watch.possible, isFalse);
    watch.onKnock(0);
    await lie(200);
    expect(watch.possible, isFalse);
  });

  test('whoever gets up within two minutes is not reported', () async {
    await ski(60);
    watch.onKnock(0);
    await lie(90);
    for (var i = 0; i < 60; i++) {
      await second(TrackPoint(time: clock, lat: at.lat - 5e-5, lon: at.lon, ele: 2000, speed: 5.5));
    }
    expect(watch.possible, isFalse);
  });

  test('not at the bottom of a lift', () async {
    await ski(60);
    recorder.setMap(
      SkiMap(
        areas: const [],
        pistes: const [],
        lifts: [
          Lift(
            id: 'l',
            name: 'Lift',
            type: LiftType.chairLift,
            line: [GeoPoint(at.lat - 4e-4, at.lon), GeoPoint(at.lat + 0.02, at.lon)],
          ),
        ],
      ),
    );
    watch.onKnock(0);
    await lie(200);
    expect(watch.possible, isFalse);
  });

  test('without news from the GPS nobody knows', () async {
    await ski(60);
    watch.onKnock(0);
    for (var i = 0; i < 300; i++) {
      await second();
    }
    expect(watch.possible, isFalse);
  });

  test('nothing without a group', () async {
    sharing = false;
    await ski(60);
    watch.onKnock(0);
    await lie(200);
    expect(watch.possible, isFalse);
  });
}
