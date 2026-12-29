import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/recording/live_message.dart';
import 'package:skitogether/recording/recorder_client.dart';
import 'package:skitogether/recording/recorder_host.dart';

import 'helpers.dart';

class FakeHost implements RecorderHost {
  bool on = true;
  bool? startedPaused;
  int stops = 0;
  final sent = <String>[];
  late void Function(Object) _onMessage;

  @override
  Future<bool> get running async => on;
  @override
  Future<bool> start({required bool paused}) async {
    startedPaused = paused;
    return on = true;
  }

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

  test('started in the background, the app goes on with an open recording', () async {
    host.on = false;
    db.setState(session.key, SessionState.paused);
    await goOnRecording(db, host, t0.add(const Duration(hours: 1)));
    expect(host.startedPaused, isTrue);
  });

  test('but not with one that was left open long ago, or when nothing records', () async {
    host.on = false;
    await goOnRecording(db, host, t0.add(const Duration(hours: 9)));
    expect(host.on, isFalse);
    expect(db.finishedSessions().single.end, fix(19).time);
    await goOnRecording(db, host, t0);
    expect(host.on, isFalse);
  });
}
