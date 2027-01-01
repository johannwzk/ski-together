import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/recording/battery_saver.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDb db;
  late DateTime clock;
  late FakeGps gps;
  late Recorder recorder;
  late BatterySaver saver;
  late int shown;
  late int cleared;

  void start() {
    recorder = Recorder(db: db, source: gps, now: () => clock)..sync();
    saver = BatterySaver(
      db: db,
      recorder: recorder,
      onShow: () => shown++,
      onClear: () => cleared++,
    );
  }

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    clock = t0;
    gps = FakeGps();
    shown = cleared = 0;
    db.createSession(name: 'Day', start: t0);
    start();
  });

  void silence(int seconds) {
    for (var i = 0; i < seconds; i++) {
      clock = clock.add(const Duration(seconds: 1));
      recorder.tick();
      saver.tick();
    }
  }

  Future<void> ski(int seconds) async {
    for (final p in skiRun(seconds)) {
      clock = p.time;
      gps.emit(p);
      await pumpEventQueue(times: 2);
      recorder.tick();
      saver.tick();
    }
  }

  test('it is said once each time it is switched on', () {
    silence(5);
    expect(shown, 0);
    saver.onState('stops');
    silence(100);
    expect((shown, cleared, saver.stopsGps), (1, 0, true));
    saver.onState('off');
    expect((shown, cleared, saver.stopsGps), (1, 1, false));
    saver.onState('stops');
    silence(5);
    expect(shown, 2);
  });

  test('not again when Android has started the recorder again', () {
    saver.onState('stops');
    silence(5);
    start();
    saver.onState('stops');
    silence(5);
    expect(shown, 1);
    saver.onState('off');
    expect(cleared, 1);
  });

  test('a saver that leaves the GPS alone is none of our business', () async {
    saver.onState('on');
    await ski(120);
    expect((shown, saver.stopsGps), (0, false));
  });

  test('a phone that saves more than it says is found out on a run', () async {
    saver.onState('on');
    await ski(120);
    silence(40);
    expect((shown, saver.stopsGps), (0, false));
    silence(40);
    expect((shown, saver.stopsGps), (1, true));
    // With the screen on there are positions, and in the pocket none again.
    await ski(5);
    expect(saver.stopsGps, isTrue);
  });

  test('silence without the saver, or before any run, proves nothing', () async {
    saver.onState('on');
    silence(600);
    expect((shown, saver.stopsGps), (0, false));
    saver.onState('off');
    await ski(120);
    silence(600);
    expect((shown, saver.stopsGps), (0, false));
  });
}
