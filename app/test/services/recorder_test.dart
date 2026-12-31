import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/recording/live_message.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

void main() {
  late String path;
  late AppDb db;
  late FakeGps gps;
  late DateTime clock;
  late List<RecorderNotice> notices;

  setUp(() {
    path = '${tempDir().path}/ski.db';
    db = openDb(path);
    gps = FakeGps();
    clock = t0;
    notices = [];
  });

  Recorder recorder([AppDb? on]) =>
      Recorder(db: on ?? db, source: gps, now: () => clock, onNotice: notices.add);

  /// Lets [seconds] pass from second [from] on, with a fix in each.
  void run(Recorder r, int from, int seconds, {bool fixes = true}) {
    for (var i = from; i < from + seconds; i++) {
      clock = t0.add(Duration(seconds: i));
      if (fixes) gps.emit(fix(i));
      r.tick();
    }
  }

  SessionRow start(Recorder r) {
    final row = db.createSession(name: 'Day', start: t0);
    r.sync();
    return row;
  }

  test('stores fixes within seconds, readable by another connection', () {
    final r = recorder();
    final s = start(r);
    run(r, 0, 100);
    final other = openDb(path);
    expect(other.points(s.key).length, greaterThanOrEqualTo(97));
    expect(other.points(s.key)[50].lat, fix(50).lat);
    expect(other.points(s.key)[50].speed, 8);
  });

  test('a map without a single fix is no trouble', () {
    const lift = Lift(
      id: 'g',
      type: LiftType.gondola,
      line: [GeoPoint(47, 10, 1000), GeoPoint(47.02, 10, 1500)],
    );
    final r = recorder();
    start(r);
    r.setMap(SkiMap(areas: const [], lifts: const [lift], pistes: const []));
    run(r, 0, 130, fixes: false);
    expect(r.status, RecorderStatus.recording);
  });

  test('continues the same session after the process was killed', () {
    final killed = recorder();
    final s = start(killed);
    run(killed, 0, 99);
    // No dispose: a kill gives no chance to tidy up.
    gps = FakeGps();
    final r = recorder(openDb(path))..sync();
    expect(r.status, RecorderStatus.recording);
    expect(r.session!.id, s.id);
    run(r, 400, 60);
    r.stop();
    expect(r.status, RecorderStatus.idle);
    expect(gps.on, isFalse);

    final saved = db.finishedSessions().single;
    final points = db.points(saved.key);
    expect(points.length, 99 + 60);
    expect(saved.start, t0);
    expect(saved.end, fix(459).time);
    expect(db.openSession(), isNull);
  });

  test('pausing turns the GPS off, survives a kill and can be resumed', () {
    var r = recorder();
    start(r);
    run(r, 0, 30);
    r.pause();
    expect(r.status, RecorderStatus.paused);
    expect(gps.on, isFalse);
    expect(db.points(r.session!.key).length, 30);

    gps = FakeGps();
    r = recorder(openDb(path))..sync();
    expect(r.status, RecorderStatus.paused);
    expect(gps.starts, 0);
    r.resume();
    expect(r.status, RecorderStatus.recording);
    run(r, 100, 10);
    r.stop();
    expect(db.points(db.finishedSessions().single.key).length, 40);
  });

  test('follows a change made by the screens even when their message was lost', () {
    final r = recorder();
    final s = start(r);
    run(r, 0, 10);
    openDb(path).setState(s.key, SessionState.finished);
    run(r, 10, 4);
    expect(r.status, RecorderStatus.idle);
    expect(db.finishedSessions().single.end.isAfter(fix(8).time), isTrue);
  });

  test('turns a silent GPS off and on, ever more patiently', () {
    final r = recorder();
    start(r);
    run(r, 0, 5);
    expect(gps.starts, 1);
    run(r, 5, 61, fixes: false);
    expect(gps.starts, 2);
    run(r, 66, 60, fixes: false);
    expect(gps.starts, 2);
    run(r, 126, 61, fixes: false);
    expect(gps.starts, 3);
    run(r, 187, 5);
    expect(db.points(r.session!.key).length, greaterThanOrEqualTo(8));
  });

  test('tries again soon after a GPS error', () {
    final r = recorder();
    start(r);
    run(r, 0, 5);
    gps.fail();
    run(r, 5, 12, fixes: false);
    expect(gps.starts, 2);
  });

  test('ignores repeated fixes but survives one from the future', () {
    final r = recorder();
    start(r);
    run(r, 0, 10);
    gps.emit(fix(9));
    expect(r.last!.time, fix(9).time);
    gps.emit(TrackPoint(time: t0.add(const Duration(days: 3)), lat: 45, lon: 1));
    run(r, 10, 100);
    r.stop();
    final points = db.points(db.finishedSessions().single.key);
    expect(points.length, greaterThan(75));
    for (var i = 1; i < points.length; i++) {
      expect(points[i].time.isAfter(points[i - 1].time), isTrue);
    }
  });

  test('keeps fixes in memory while the database is locked', () {
    final r = recorder();
    final s = start(r);
    run(r, 0, 6);
    db.close();
    run(r, 6, 6);
    expect(r.storageError, isNotNull);
    expect(r.snapshot().pointCount, 12);
    const nothing = LiveSnapshot(status: RecorderStatus.idle);
    expect(decodeLive(LiveEncoder().encode(r.snapshot()), nothing)!.saveFailed, isTrue);
    db = openDb(path);
    expect(db.points(s.key).length, 6);
  });

  test('goes on saving after a second recorder has written the same session', () {
    final first = recorder();
    final s = start(first);
    run(first, 0, 30);
    final firstGps = gps;
    gps = FakeGps();
    final second = recorder(openDb(path))..sync();
    run(second, 30, 30);
    gps = firstGps;
    run(first, 60, 30);
    expect(first.storageError, isNull);
    expect(first.snapshot().pointCount, 90);
    expect([for (final p in db.points(s.key)) p.time], [for (var i = 0; i < 90; i++) fix(i).time]);
  });

  test('a stop that cannot be saved waits until it can, and loses nothing', () {
    final r = recorder();
    start(r);
    run(r, 0, 30);
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    raw.execute('ALTER TABLE points RENAME TO gone');
    run(r, 30, 30);
    r.stop();
    expect(r.status, RecorderStatus.recording);
    expect(r.snapshot().saveFailed, isTrue);
    raw.execute('ALTER TABLE gone RENAME TO points');
    run(r, 60, 3, fixes: false);
    expect(r.status, RecorderStatus.idle);
    expect(r.storageError, isNull);
    expect(db.points(db.finishedSessions().single.key).length, 60);
  });

  test('a session left open long ago is stale, a long lunch is not', () {
    final r = recorder();
    final s = start(r);
    run(r, 0, 60);
    expect(Recorder.isStale(db, s, t0.add(const Duration(hours: 2))), isFalse);
    expect(Recorder.isStale(db, s, t0.add(const Duration(hours: 5))), isTrue);
  });

  test('a pause that was forgotten ends the session', () {
    final r = recorder();
    start(r);
    run(r, 0, 60);
    r.pause();
    clock = t0.add(const Duration(hours: 7));
    for (var i = 0; i < 60; i++) {
      r.tick();
    }
    expect(r.status, RecorderStatus.idle);
    expect(db.finishedSessions().single.end, fix(59).time);
  });

  test('while paused, asks once the person has moved on', () {
    final r = recorder();
    final s = start(r);
    run(r, 0, 30);
    r.pause();
    run(r, 30, 1100, fixes: false);
    expect(gps.on, isFalse);
    run(r, 1130, 110, fixes: false);
    expect(gps.on, isTrue);
    gps.emit(fix(40));
    expect(gps.on, isFalse);
    expect(notices, isEmpty);
    run(r, 1240, 180, fixes: false);
    expect(gps.on, isTrue);
    gps.emit(fix(100));
    expect(notices, [RecorderNotice.stillPaused]);
    run(r, 1420, 600, fixes: false);
    expect(gps.on, isFalse);
    expect(db.points(s.key).length, 30);

    r.resume();
    expect(gps.on, isTrue);
    run(r, 2020, 10);
    expect(db.points(s.key).length, greaterThan(37));
  });

  test('looks only briefly while paused in a place without signal', () {
    final r = recorder();
    start(r);
    r.pause();
    run(r, 0, 1201, fixes: false);
    expect(gps.on, isTrue);
    run(r, 1201, 20, fixes: false);
    expect(gps.on, isFalse);
  });

  test('a look without a recording ends with a good fix, or without one', () {
    final r = recorder()..sync();
    final seen = <TrackPoint>[];
    r.peek(seen.add, seconds: 60);
    gps.emit(fix(1, accuracy: 400));
    expect((gps.on, seen.length), (true, 0));
    gps.emit(fix(2));
    expect((gps.on, seen.length), (false, 1));

    r.peek(seen.add, seconds: 60);
    run(r, 3, 59, fixes: false);
    expect(gps.on, isTrue);
    run(r, 62, 1, fixes: false);
    expect((gps.on, seen.length), (false, 1));
    expect(r.status, RecorderStatus.idle);
  });

  test('a recording takes the GPS over from a look', () {
    final r = recorder()..sync();
    final seen = <TrackPoint>[];
    r.peek(seen.add, seconds: 60);
    final s = start(r);
    run(r, 0, 100);
    expect((gps.on, seen.length), (true, 0));
    expect(db.points(s.key).length, greaterThanOrEqualTo(97));
    r.peek(seen.add);
    expect(gps.starts, 2);
  });

  group('a forgotten stop', () {
    DateTime local(int day, int hour, [int minute = 0]) =>
        DateTime(2026, 1, day, hour, minute).toUtc();

    Recorder startAt(DateTime time) {
      clock = time;
      final r = recorder();
      db.createSession(name: 'Day', start: time);
      r.sync();
      return r;
    }

    /// Until [end], with a fix each minute, [speed] in m/s.
    void pass(Recorder r, DateTime end, {double speed = 0, bool fixes = true}) {
      while (clock.isBefore(end)) {
        clock = clock.add(const Duration(minutes: 1));
        if (fixes) {
          final from = r.last?.lat ?? 45;
          gps.emit(TrackPoint(time: clock, lat: from + speed * 60 / 111195, lon: 1, accuracy: 5));
        }
        for (var i = 0; i < 60; i++) {
          r.tick();
        }
      }
    }

    test('ends after three hours still in the evening', () {
      final r = startAt(local(10, 16));
      pass(r, local(10, 17), speed: 15);
      pass(r, local(10, 19, 55));
      expect(r.status, RecorderStatus.recording);
      expect(notices, isEmpty);
      pass(r, local(10, 20, 5));
      expect(r.status, RecorderStatus.idle);
      expect(notices, [RecorderNotice.savedByItself]);
    });

    test('is none while still on the way home, until four in the morning', () {
      final r = startAt(local(10, 16));
      pass(r, local(11, 3, 55), speed: 25);
      expect(r.status, RecorderStatus.recording);
      pass(r, local(11, 4, 5), speed: 25);
      expect(r.status, RecorderStatus.idle);
      expect(notices, [RecorderNotice.savedByItself]);
    });

    test('is none on an early start or a long lunch', () {
      final r = startAt(local(10, 3));
      pass(r, local(10, 9), speed: 25);
      pass(r, local(10, 14));
      expect(r.status, RecorderStatus.recording);
    });

    test('counts from when recording was continued', () {
      final r = startAt(local(10, 16));
      pass(r, local(10, 17), speed: 15);
      r.pause();
      pass(r, local(10, 19, 50), fixes: false);
      r.resume();
      pass(r, local(10, 22, 40));
      expect(r.status, RecorderStatus.recording);
      pass(r, local(10, 23));
      expect(r.status, RecorderStatus.idle);
    });

    test('goes unmentioned when nothing was recorded', () {
      final r = startAt(local(10, 16));
      pass(r, local(10, 20, 5), fixes: false);
      expect(r.status, RecorderStatus.idle);
      expect(notices, isEmpty);
    });
  });

  test('with only the rough location allowed nothing is recorded or shown', () {
    final r = recorder();
    start(r);
    for (var i = 0; i < 1800; i++) {
      clock = t0.add(Duration(seconds: i));
      if (i % 600 == 0) gps.emit(fix(i, accuracy: 2000));
      r.tick();
    }
    final live = r.snapshot();
    expect(live.last, isNull);
    expect(live.gpsOk, isFalse);
    expect(live.segments, isEmpty);
    expect(live.stats.maxSpeed, isNull);

    // The exact one is allowed after all.
    run(r, 1800, 60);
    expect(r.snapshot().gpsOk, isTrue);
    expect(db.points(r.session!.key).map((p) => p.accuracy), everyElement(4));
  });

  test('stopping without any fix leaves nothing behind', () {
    final r = recorder();
    start(r);
    r.stop();
    expect(db.finishedSessions(), isEmpty);
    expect(db.openSession(), isNull);
  });

  test('screens rebuild the same snapshot from messages', () {
    final r = recorder();
    start(r);
    final encoder = LiveEncoder();
    var seen = const LiveSnapshot(status: RecorderStatus.idle);
    for (var i = 0; i < 600; i++) {
      // Down, then up slowly, then down again.
      final up = i >= 200 && i < 400;
      final along = i < 200
          ? i * 8.0
          : up
          ? 1600 - (i - 200) * 4.0
          : 800 + (i - 400) * 8.0;
      clock = t0.add(Duration(seconds: i));
      gps.emit(
        TrackPoint(
          time: clock,
          lat: 45 + along / 111195,
          lon: 1,
          ele: 2000 - along * 0.25,
          speed: up ? 4 : 8,
          accuracy: 4,
        ),
      );
      r.tick();
      final next = decodeLive(encoder.encode(r.snapshot()), seen);
      expect(next, isNotNull);
      seen = next!;
    }
    final truth = r.snapshot();
    expect(seen.segments.length, truth.segments.length);
    expect(seen.segments.any((s) => s.kind == SegmentKind.lift), isTrue);
    expect(seen.segments.last.endIndex, truth.segments.last.endIndex);
    expect(seen.pointCount, 600);
    expect(seen.gpsOk, isTrue);
    expect(seen.activity.kind, truth.activity.kind);

    // Somebody who missed the beginning has to ask for everything.
    final late = decodeLive(encoder.encode(truth), const LiveSnapshot(status: RecorderStatus.idle));
    expect(late, isNull);
    encoder.reset();
    expect(
      decodeLive(encoder.encode(truth), const LiveSnapshot(status: RecorderStatus.idle)),
      isNotNull,
    );
  });
}
