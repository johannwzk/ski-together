import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/help_outbox.dart';
import 'package:skitogether/group/membership.dart';
import 'package:skitogether/recording/permissions.dart';
import 'package:skitogether/recording/recorder.dart';
import 'package:skitogether/recording/recorder_client.dart';
import 'package:skitogether/recording/recorder_host.dart';
import 'package:skitogether/recording/ski_times.dart';
import 'package:skitogether/recording/ski_times_client.dart';

import 'helpers.dart';

class _Permissions implements RecordingPermissions {
  RecordingIssue? issue;

  @override
  Future<RecordingIssue?> blocker() async => issue;
  @override
  Future<List<RecordingIssue>> check() async => [?issue];
  @override
  Future<void> fix(RecordingIssue issue) async {}

  @override
  Future<RecordingIssue?> noPositions() async => null;
}

class _Host implements RecorderHost {
  bool on = false;
  int starts = 0;

  @override
  Future<bool> get running async => on;
  @override
  Future<bool> start({bool paused = false, bool onlyHelp = false}) async {
    starts++;
    return on = true;
  }

  @override
  Future<void> restart() async {}
  @override
  Future<void> stop() async => on = false;
  @override
  void send(String message) {}
  @override
  void listen(void Function(Object message) onMessage) {}
}

/// On the day of the tests, in local time.
DateTime at(int hour, [int minute = 0, int day = 10]) => DateTime(2026, 1, day, hour, minute);

final _times = SkiTimes(lastDay: at(0, 0, 12));

void main() {
  late AppDb db;
  setUp(() => db = openDb('${tempDir().path}/ski.db')..skiTimes = _times);

  group('is it time', () {
    test('between the hours, up to and including the last day', () {
      expect(db.skiTimeAt(at(8, 59)), isFalse);
      expect(db.skiTimeAt(at(9).toUtc()), isTrue);
      expect(db.skiTimeAt(at(15, 59)), isTrue);
      expect(db.skiTimeAt(at(16)), isFalse);
      expect(db.skiTimeAt(at(10, 0, 12)), isTrue);
      expect(db.skiTimeAt(at(10, 0, 13)), isFalse);
      db.skiTimes = null;
      expect(db.skiTimeAt(at(10)), isFalse);
    });

    test('not again on a day that was ended, but the next day', () {
      db.skiTimeDone(at(8, 30));
      expect(db.skiTimeAt(at(9)), isTrue, reason: 'ended before it was time');
      db.skiTimeDone(at(11));
      expect(db.skiTimeAt(at(11, 1)), isFalse);
      expect(db.skiTimeAt(at(9, 0, 11)), isTrue);
    });

    test('the hours are remembered while switched off', () {
      db.skiTimes = SkiTimes(from: 510, to: 990, lastDay: at(0));
      db.skiTimes = null;
      expect(db.skiTimes, isNull);
      final again = db.skiTimesLike(at(0, 0, 20));
      expect((again.from, again.to, again.lastDay), (510, 990, at(0, 0, 20)));
    });

    test('only on the chosen weekdays, remembered while switched off too', () {
      // The 10th is a Saturday.
      db.skiTimes = SkiTimes(days: const {6, 7}, lastDay: at(0, 0, 20));
      expect(db.skiTimeAt(at(10)), isTrue);
      expect(db.skiTimeAt(at(10, 0, 11)), isTrue);
      expect(db.skiTimeAt(at(10, 0, 12)), isFalse);
      expect(db.skiTimeAt(at(10, 0, 17)), isTrue);
      db.skiTimes = null;
      expect(db.skiTimesLike(at(0)).days, {6, 7});
    });

    test('times kept without weekdays mean every day', () {
      db.putJson('skiTimes', {'from': 510, 'to': 990, 'lastDay': '2026-01-12'});
      expect((db.skiTimes!.from, db.skiTimes!.days), (510, SkiTimes.everyDay));
    });

    test('phone and screen starting at the same moment make one session', () {
      db.startSkiTime(at(9));
      final first = db.openSession()!;
      db.startSkiTime(at(9));
      expect(db.openSession()!.id, first.id);
      expect(db.startedByItself(first), isTrue);
    });
  });

  group('recorder', () {
    late FakeGps gps;
    late DateTime clock;
    late List<RecorderNotice> notices;
    late Recorder r;

    setUp(() {
      gps = FakeGps();
      notices = [];
      r = Recorder(db: db, source: gps, now: () => clock, onNotice: notices.add);
    });

    /// Sits where the last fix was.
    void rest(int minutes) {
      for (var i = 0; i < minutes * 60 && r.status != RecorderStatus.idle; i++) {
        clock = clock.add(const Duration(seconds: 1));
        if (r.last case final p? when i % 5 == 0) {
          gps.emit(
            TrackPoint(
              time: clock.toUtc(),
              lat: p.lat,
              lon: p.lon,
              ele: p.ele,
              speed: 0,
              accuracy: 5,
            ),
          );
        }
        r.tick();
      }
    }

    /// Skis for 400 seconds from [start] on.
    void ski(DateTime start) {
      for (final p in skiRun(400)) {
        clock = start.add(p.time.difference(t0));
        gps.emit(
          TrackPoint(
            time: clock.toUtc(),
            lat: p.lat,
            lon: p.lon,
            ele: p.ele,
            speed: p.speed,
            accuracy: p.accuracy,
          ),
        );
        r.tick();
      }
    }

    void begin(DateTime time, {bool byHand = false}) {
      clock = time;
      byHand ? db.createSession(name: 'Day', start: time) : db.startSkiTime(time);
      r.sync();
    }

    test('a run over the end is not cut off, an hour later it is over', () {
      begin(at(15, 40));
      ski(at(15, 57));
      final down = clock;
      expect(down.isAfter(at(16, 3)), isTrue);
      expect(r.status, RecorderStatus.recording);
      rest(57);
      expect(r.status, RecorderStatus.recording);
      rest(5);
      expect(r.status, RecorderStatus.idle);
      final day = db.finishedSessions().single;
      expect(day.stats!.runCount, 1);
      expect(day.end.difference(down).inMinutes.abs(), lessThan(3), reason: 'without the hour');
      expect(db.points(day.key).last.time.isAfter(day.end), isFalse);
      expect(notices, [RecorderNotice.savedByItself]);
      expect(db.skiTimeAt(clock), isFalse);
    });

    test('the last run after a long stop in a hut is part of the day', () {
      begin(at(15, 40));
      ski(at(15, 50));
      rest(50);
      ski(clock);
      final down = clock;
      rest(62);
      expect(r.status, RecorderStatus.idle);
      final day = db.finishedSessions().single;
      expect(day.end.difference(down).inMinutes.abs(), lessThan(3));
    });

    test('at the end of a day without skiing nothing is left', () {
      begin(at(15, 40));
      gps.emit(fix(0));
      rest(59);
      expect(r.status, RecorderStatus.recording);
      rest(3);
      expect(r.status, RecorderStatus.idle);
      expect(db.finishedSessions(), isEmpty);
      expect(db.openSession(), isNull);
      expect(notices, isEmpty);
    });

    test('does not end by itself while my call for help is out', () async {
      final help = HelpOutbox(
        db: db,
        client: MockClient((_) async => throw http.ClientException('no reception')),
        now: () => clock.toUtc(),
      );
      final group = GroupState(
        id: 'g',
        name: 'Crew',
        inviteCode: 'code',
        expiresAt: at(0, 0, 12).toUtc(),
        members: const [Member(id: 'me', name: 'Alex', color: 1)],
      );
      StoredMembership(
        server: Uri.parse('https://ski.example'),
        memberId: 'me',
        token: 'token',
        group: group,
      ).write(db);
      begin(at(15, 40));
      ski(at(15, 50));
      help.call(const GeoPoint(47, 10), 5);
      rest(300);
      expect(r.status, RecorderStatus.recording);
      final session = db.openSession()!;
      expect(Recorder.isStale(db, session, clock.add(const Duration(hours: 6))), isFalse);
      // Taken back, but the friends do not know yet.
      help.end();
      rest(2);
      expect(r.status, RecorderStatus.recording);
      help.clear();
      expect(Recorder.isStale(db, session, clock.add(const Duration(hours: 6))), isTrue);
      rest(2);
      expect(r.status, RecorderStatus.idle);
      expect(notices, [RecorderNotice.savedByItself]);
    });

    test('stopping it by hand keeps even that', () {
      begin(at(10));
      gps.emit(fix(0));
      rest(1);
      r.stop();
      expect(db.finishedSessions(), hasLength(1));
      expect(db.skiTimeAt(at(12)), isFalse);
    });

    test('started by hand it goes on after the end', () {
      begin(at(8, 30), byHand: true);
      ski(at(15));
      rest(120);
      expect(r.status, RecorderStatus.recording);
    });

    test('a break at the end of the time ends it', () {
      begin(at(15, 0));
      ski(at(15, 1));
      clock = at(15, 55);
      r.pause();
      rest(58);
      expect(r.status, RecorderStatus.paused);
      rest(6);
      expect(r.status, RecorderStatus.idle);
      expect(db.finishedSessions(), hasLength(1));
    });
  });

  group('app opened', () {
    late _Host host;
    late _Permissions permissions;
    late DateTime clock;
    late RecorderClient client;

    setUp(() {
      host = _Host();
      permissions = _Permissions();
      clock = at(10);
      client = RecorderClient(db: db, host: host, permissions: permissions, now: () => clock);
    });

    Future<void> open(WidgetTester tester) async {
      final opened = client.init();
      await tester.pump();
      await tester.pump(const Duration(seconds: 7));
      await opened;
      addTearDown(client.dispose);
    }

    testWidgets('starts what the phone could not start', (tester) async {
      await open(tester);
      expect(host.starts, 1);
      expect(db.startedByItself(db.openSession()!), isTrue);
      client.dispose();
    });

    testWidgets('leaves it to a recorder that is just coming up', (tester) async {
      host.on = true;
      await open(tester);
      expect(db.openSession(), isNull);
      client.dispose();
    });

    testWidgets('not without the permission, but as soon as it is there', (tester) async {
      permissions.issue = RecordingIssue.locationPermission;
      await open(tester);
      expect(db.openSession(), isNull);
      permissions.issue = null;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 7));
      expect(host.starts, 1);
      client.dispose();
    });

    testWidgets('stopped by hand it stays off for the day', (tester) async {
      await open(tester);
      final stopped = client.stop();
      await tester.pump(const Duration(seconds: 7));
      await stopped;
      await tester.pump(const Duration(seconds: 20));
      expect(db.openSession(), isNull);
      expect(host.starts, 1);
      client.dispose();
    });

    testWidgets('an open recording waits for the permission', (tester) async {
      db.skiTimes = null;
      db.createSession(name: 'Day', start: at(9, 30));
      permissions.issue = RecordingIssue.locationPermission;
      await open(tester);
      expect(host.starts, 0, reason: 'the service would crash the app');
      expect(db.openSession(), isNotNull);
      permissions.issue = null;
      await tester.pump(const Duration(seconds: 5));
      expect(host.starts, 1);
      client.dispose();
    });

    testWidgets('a day left open without skiing is not kept', (tester) async {
      db.startSkiTime(at(9));
      db.addPoints(db.openSession()!.key, 0, [for (var i = 0; i < 100; i++) fix(i, speed: 0)]);
      clock = at(20);
      await open(tester);
      expect(db.openSession(), isNull);
      expect(db.finishedSessions(), isEmpty);
      client.dispose();
    });
  });

  group('settings', () {
    final calls = <MethodCall>[];

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      calls.clear();
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('skitogether/skiTimes');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    SkiTimesClient client({DateTime? now, DateTime? groupEnd}) => SkiTimesClient(
      db: db,
      alarm: SkiTimesAlarm(() => {'serviceId': 1}),
      groupEnd: () => groupEnd,
      onChanged: () async {},
      now: () => now ?? at(10),
    );

    test('over after the last day', () {
      expect(client(now: at(23, 0, 12)).times.value, isNotNull);
      expect(client(now: at(0, 1, 13)).times.value, isNull);
    });

    test('suggests the end of the group, else a week', () {
      expect(client(groupEnd: at(5, 0, 17)).suggestion.lastDay, at(5, 0, 17));
      expect(client(groupEnd: at(5, 0, 9)).suggestion.lastDay, at(0, 0, 16));
      expect(client().suggestion.lastDay, at(0, 0, 16));
    });

    test('skips today, before it begins too, whatever becomes of the times', () async {
      var checks = 0;
      final c = SkiTimesClient(
        db: db,
        alarm: SkiTimesAlarm(() => {}),
        groupEnd: () => null,
        onChanged: () async => checks++,
        now: () => at(8),
      );
      expect(c.skipped.value, isNull);
      await c.skipToday(true);
      expect(c.skipped.value, at(0));
      expect(calls.last.arguments, containsPair('skipped', '2026-01-10'));
      await c.save(SkiTimes(from: 600, lastDay: at(0, 0, 12)));
      expect(c.skipped.value, at(0));
      expect(db.skiTimeAt(at(10)), isFalse);
      expect(db.skiTimeAt(at(10, 0, 11)), isTrue);

      checks = 0;
      await c.skipToday(false);
      expect(c.skipped.value, isNull);
      expect(calls.last.arguments, containsPair('skipped', ''));
      expect(db.skiTimeAt(at(10)), isTrue);
      expect(checks, 1, reason: 'recording may have to start now');
    });

    test('a day stopped by hand counts as skipped', () {
      final c = client();
      db.skiTimeDone(at(11));
      c.refresh();
      expect(c.skipped.value, at(0));
    });

    test('tells the phone', () async {
      final c = client();
      await c.save(SkiTimes(from: 510, to: 960, days: const {1, 3}, lastDay: at(0, 0, 14)));
      expect(calls.last.arguments, containsPair('from', 510));
      expect(calls.last.arguments, containsPair('days', '13'));
      expect(calls.last.arguments, containsPair('lastDay', '2026-01-14'));
      expect(calls.last.arguments, containsPair('start', '{"serviceId":1}'));
      await c.save(null);
      expect(calls.last.arguments, isNull);
      expect(c.times.value, isNull);
    });
  });
}
