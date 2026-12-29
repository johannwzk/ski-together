import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/recording/live_message.dart';
import 'package:skitogether/recording/permissions.dart';
import 'package:skitogether/recording/recorder_client.dart';
import 'package:skitogether/recording/recorder_host.dart';

import 'helpers.dart';

class FakeHost implements RecorderHost {
  bool on = true;
  int stops = 0;
  final sent = <String>[];
  late void Function(Object) _onMessage;

  @override
  Future<bool> get running async => on;
  @override
  Future<bool> start({required bool paused}) async => on = true;
  @override
  Future<void> restart() async {}
  @override
  Future<void> stop() async {
    stops++;
    on = false;
  }

  @override
  void send(String message) => sent.add(message);
  @override
  void listen(void Function(Object message) onMessage) => _onMessage = onMessage;

  void report(LiveSnapshot s) => _onMessage(LiveEncoder().encode(s));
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

    LiveSnapshot at(TrackPoint p) => LiveSnapshot(
      status: RecorderStatus.recording,
      sessionId: session.id,
      last: p,
      gpsOk: true,
    );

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
