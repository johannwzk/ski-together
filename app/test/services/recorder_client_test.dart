import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/group_api.dart';
import 'package:skitogether/group/help_outbox.dart';
import 'package:skitogether/group/membership.dart';
import 'package:skitogether/recording/live_message.dart';
import 'package:skitogether/recording/permissions.dart';
import 'package:skitogether/recording/recorder_client.dart';
import 'package:skitogether/recording/recorder_host.dart';
import 'package:skitogether/recording/recorder_service.dart';

import 'helpers.dart';

class FakeHost implements RecorderHost {
  bool on = true;
  int stops = 0;
  int restarts = 0;

  /// Holds up a check that asks whether the service runs.
  Completer<void>? busy;

  /// For each start whether it was only for a call for help.
  final starts = <bool>[];
  final sent = <String>[];
  late void Function(Object) _onMessage;

  @override
  Future<bool> get running async {
    await busy?.future;
    return on;
  }

  @override
  Future<bool> start({bool paused = false, bool onlyHelp = false}) async {
    starts.add(onlyHelp);
    return on = true;
  }

  @override
  Future<void> restart() async => restarts++;
  @override
  Future<void> stop() async {
    stops++;
    on = false;
  }

  @override
  void send(String message) => sent.add(message);
  @override
  void listen(void Function(Object message) onMessage) => _onMessage = onMessage;

  void report(LiveSnapshot s) => reportJson(LiveEncoder().encode(s));
  void reportJson(Map<String, Object?> message) => _onMessage(message);
  void answer() => _onMessage(RecorderMessage.here);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDb db;
  late FakeHost host;
  late RecorderClient client;
  late SessionRow session;
  late int ended;

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    session = db.createSession(name: 'Day', start: t0);
    db.addPoints(session.key, 0, [for (var i = 0; i < 20; i++) fix(i)]);
    host = FakeHost();
    ended = 0;
    client = RecorderClient(db: db, host: host, now: () => t0, onSessionEnded: () => ended++);
  });

  LiveSnapshot live({bool saveFailed = false}) =>
      LiveSnapshot(status: RecorderStatus.recording, sessionId: session.id, saveFailed: saveFailed);

  /// Presses stop with a recorder that does not answer.
  Future<void> stop(WidgetTester tester) async {
    final stopped = client.stop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    await stopped;
  }

  testWidgets('a recorder that does not answer is stopped', (tester) async {
    await client.init();
    host.report(live());
    await stop(tester);
    expect(host.stops, 1);
    expect(ended, 1);
    expect(db.finishedSessions().single.end, fix(19).time);
    client.dispose();
  });

  testWidgets('one that still has unsaved points is left alone until it has saved', (tester) async {
    await client.init();
    host.report(live(saveFailed: true));
    await stop(tester);
    host.sent.clear();
    await tester.pump(const Duration(seconds: 6));
    expect(host.stops, 0);
    expect(host.sent, contains('watch'));
    expect(client.live.value.saveFailed, isTrue);

    host.report(const LiveSnapshot(status: RecorderStatus.idle));
    expect(client.live.value.status, RecorderStatus.idle);
    expect(ended, 1);
    client.dispose();
  });

  testWidgets('if that one is killed, the stored part is a proper session', (tester) async {
    await client.init();
    host.report(live(saveFailed: true));
    await stop(tester);
    host.on = false;
    await tester.pump(const Duration(seconds: 6));
    expect(client.live.value.status, RecorderStatus.idle);
    expect(db.finishedSessions().single.end, fix(19).time);
    client.dispose();
  });

  testWidgets('short breaks count as skiing only on the screens', (tester) async {
    final settings = ValueNotifier(const AppSettings());
    client = RecorderClient(db: db, host: host, settings: settings, now: () => t0);
    await client.init();
    Segment part(SegmentKind kind, int from, int to) => Segment(
      kind: kind,
      startIndex: from,
      endIndex: to,
      start: fix(from).time,
      end: fix(to).time,
      distanceM: 100,
      ascentM: 0,
      descentM: 50,
    );
    final day = [
      part(SegmentKind.run, 0, 100),
      part(SegmentKind.rest, 100, 200),
      part(SegmentKind.run, 200, 300),
      part(SegmentKind.lift, 300, 400),
    ];
    final encoder = LiveEncoder();
    void report(int count) => host.reportJson(
      encoder.encode(
        LiveSnapshot(
          status: RecorderStatus.recording,
          sessionId: session.id,
          stats: computeStats(const [], day.sublist(0, count)),
          segments: day.sublist(0, count),
        ),
      ),
    );
    List<String> shown() => [for (final s in client.live.value.segments) s.kind.name];

    report(3);
    expect(shown(), ['run', 'rest', 'run']);
    settings.value = const AppSettings(joinShortBreaks: true);
    expect(shown(), ['run']);
    expect(client.live.value.stats.runCount, 1);
    // Only what is new comes, and continues what the recorder said, not what is shown.
    report(4);
    expect(shown(), ['run', 'lift']);
    settings.value = const AppSettings();
    expect(shown(), ['run', 'rest', 'run', 'lift']);
    expect(client.live.value.stats.runCount, 2);
    client.dispose();
  });

  group('a call for help', () {
    late HelpOutbox help;
    late DateTime clock;

    Future<void> connect({RecordingIssue? issue}) async {
      clock = t0;
      db.finishSession(session.key);
      host.on = false;
      StoredMembership(
        server: Uri.parse('https://ski.example'),
        memberId: 'me',
        token: 'token',
        group: GroupState(
          id: 'g',
          name: 'Crew',
          inviteCode: 'code',
          expiresAt: t0.add(const Duration(hours: 9)),
          members: const [],
        ),
      ).write(db);
      help = HelpOutbox(db: db, client: phoneClient(), now: () => t0);
      client = RecorderClient(db: db, host: host, permissions: _Allowed(issue), now: () => clock);
      await client.init();
      await pumpEventQueue();
    }

    Future<void> changed() async {
      client.notifyHelp();
      await pumpEventQueue();
    }

    test('gets the service without a recording, and only once', () async {
      await connect();
      expect(host.starts, isEmpty);
      expect(client.runs.value, isFalse);
      help.call(const GeoPoint(47, 10), 5);
      await changed();
      expect(host.starts, [true]);
      expect(client.runs.value, isTrue);
      help.call(const GeoPoint(47, 10.1), 5);
      await changed();
      expect(host.starts, [true]);
      expect(client.live.value.status, RecorderStatus.idle);

      // It has ended by itself.
      help.clear();
      host.on = false;
      await changed();
      expect(host.starts, [true]);
      expect(client.runs.value, isFalse);
      client.dispose();
    });

    test('gets it at once, also in the middle of a check', () async {
      await connect();
      final seen = <bool?>[];
      client.runs.addListener(() => seen.add(client.runs.value));
      host.busy = Completer();
      final check = client.notifySkiTimes();
      help.call(null, null);
      client.notifyHelp();
      expect(seen, [null], reason: 'nobody is told to keep the app open');
      host.busy!.complete();
      await check;
      expect(host.starts, [true]);
      expect(seen, [null, true]);
      client.dispose();
    });

    test('gets the service back when a recording had to be ended with it', () async {
      await connect();
      await client.start();
      host.starts.clear();
      final stopped = client.stop();
      help.call(null, null);
      client.notifyHelp();
      // The recorder does not answer.
      await stopped;
      await pumpEventQueue();
      expect(host.stops, 1);
      expect(host.starts, [true]);
      expect(client.runs.value, isTrue);
      client.dispose();
    });

    test('restarts a service that never came up', () async {
      await connect();
      help.call(null, null);
      await changed();
      for (var i = 0; i < 10; i++) {
        host.answer();
        clock = clock.add(const Duration(seconds: 5));
        await changed();
      }
      expect(host.restarts, 0);
      for (var i = 0; i < 6; i++) {
        clock = clock.add(const Duration(seconds: 5));
        await changed();
      }
      expect(host.restarts, 1);
      client.dispose();
    });

    test('hands the service over to a recording', () async {
      await connect();
      help.call(null, null);
      await changed();
      host.sent.clear();
      await client.start();
      await pumpEventQueue();
      expect(db.openSession(), isNotNull);
      expect(host.starts, [true]);
      expect(host.sent, contains('sync'));
      client.dispose();
    });

    test('has to do with the open app without the permission', () async {
      await connect(issue: RecordingIssue.locationPermission);
      final seen = <bool?>[];
      client.runs.addListener(() => seen.add(client.runs.value));
      help.call(null, null);
      await changed();
      // Every attempt to send it says so.
      await changed();
      expect(host.starts, isEmpty);
      expect(seen, [null, false]);
      client.dispose();
    });
  });

  group('my place', () {
    late StreamController<TrackPoint> phone;
    late List<TrackPoint> seen;

    Future<void> look({RecordingIssue? issue}) async {
      phone = StreamController();
      client = RecorderClient(
        db: db,
        host: host,
        permissions: _Allowed(issue),
        now: () => t0,
        elsewhere: () => phone.stream,
      );
      await client.init();
      seen = [];
    }

    LiveSnapshot at(TrackPoint p) =>
        LiveSnapshot(status: RecorderStatus.recording, sessionId: session.id, last: p, gpsOk: true);

    test('comes from the recording while there is one', () async {
      await look();
      host.report(at(fix(1)));
      final listening = client.locate().listen(seen.add);
      await pumpEventQueue();
      host.report(at(fix(2)));
      await pumpEventQueue();
      expect(seen.map((p) => p.time), [fix(1).time, fix(2).time]);
      expect(phone.hasListener, isFalse);
      await listening.cancel();
      host.report(at(fix(3)));
      expect(seen, hasLength(2));
      client.dispose();
    });

    test('else from the phone, never going back in time', () async {
      await look();
      final listening = client.locate().listen(seen.add);
      await pumpEventQueue();
      phone
        ..add(fix(5))
        ..add(fix(4))
        ..addError('no location')
        ..add(fix(6));
      await pumpEventQueue();
      expect(seen.map((p) => p.time), [fix(5).time, fix(6).time]);
      await listening.cancel();
      expect(phone.hasListener, isFalse);
      client.dispose();
    });

    test('is empty without permission', () async {
      await look(issue: RecordingIssue.locationPermission);
      var done = false;
      client.locate().listen(seen.add, onDone: () => done = true);
      await pumpEventQueue();
      expect((seen.length, done), (0, true));
      client.dispose();
    });
  });
}

class _Allowed extends RecordingPermissions {
  const _Allowed(this.issue);
  final RecordingIssue? issue;

  @override
  Future<RecordingIssue?> blocker() async => issue;
}
