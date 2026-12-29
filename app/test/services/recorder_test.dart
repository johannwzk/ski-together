import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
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

  setUp(() {
    path = '${tempDir().path}/ski.db';
    db = openDb(path);
    gps = FakeGps();
    clock = t0;
  });

  Recorder recorder([AppDb? on]) => Recorder(db: on ?? db, source: gps, now: () => clock);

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
      final along = i < 200 ? i * 8.0 : up ? 1600 - (i - 200) * 4.0 : 800 + (i - 400) * 8.0;
      clock = t0.add(Duration(seconds: i));
      gps.emit(TrackPoint(
        time: clock,
        lat: 45 + along / 111195,
        lon: 1,
        ele: 2000 - along * 0.25,
        speed: up ? 4 : 8,
        accuracy: 4,
      ));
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
