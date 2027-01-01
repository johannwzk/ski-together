import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/membership.dart';
import 'package:skitogether/recording/position_sharer.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

void main() {
  late AppDb db;
  late DateTime clock;
  late FakeGps gps;
  late Recorder recorder;
  late PositionSharer sharer;
  late http.Response Function() answer;
  late int battery;
  late double lat;

  /// How far the clock of the phone is from the time of the GPS.
  late Duration wrong;

  /// Seconds after [t0] at which a position was sent.
  late List<int> sent;

  /// What each of them said about the battery saver.
  late List<Object?> savers;

  /// Whether they spoke of a possible accident.
  late List<Object?> accidents;
  late bool saver;
  late bool accident;

  void startRecorder() {
    recorder = Recorder(db: db, source: gps, now: () => clock.add(wrong))..sync();
    sharer = PositionSharer(
      db: db,
      recorder: recorder,
      battery: () async => battery,
      batterySaver: () => saver,
      possibleAccident: () => accident,
      client: MockClient((request) async {
        if (request.url.path == '/api/position') {
          sent.add(clock.difference(t0).inSeconds);
          final said = jsonDecode(request.body) as Map;
          savers.add(said['batterySaver']);
          accidents.add(said['possibleAccident']);
        }
        return answer();
      }),
    );
  }

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    clock = t0;
    gps = FakeGps();
    sent = [];
    savers = [];
    accidents = [];
    accident = false;
    saver = false;
    battery = 80;
    lat = 45;
    wrong = Duration.zero;
    answer = () => http.Response('{}', 200);
    StoredMembership(
      server: Uri.parse('https://ski.example'),
      memberId: 'a',
      token: 'token',
      group: GroupState(
        id: 'g',
        name: 'Crew',
        inviteCode: 'code',
        // Over as far as this phone knows, which is no reason to stop.
        expiresAt: t0.subtract(const Duration(hours: 1)),
        members: const [],
      ),
    ).write(db);
    db.createSession(name: 'Day', start: t0);
    startRecorder();
  });

  /// Without a [speed] the GPS is silent.
  Future<void> pass(int seconds, {required double? speed}) async {
    for (var i = 0; i < seconds; i++) {
      clock = clock.add(const Duration(seconds: 1));
      if (speed != null) {
        lat -= speed / 111195;
        gps.emit(TrackPoint(time: clock, lat: lat, lon: 1, speed: speed, accuracy: 5));
      }
      recorder.tick();
      sharer.tick();
      await pumpEventQueue(times: 5);
    }
  }

  test('friends get no position while only the rough location is allowed', () async {
    for (var i = 0; i < 120; i++) {
      clock = clock.add(const Duration(seconds: 1));
      if (i % 30 == 0) gps.emit(TrackPoint(time: clock, lat: lat, lon: 1, accuracy: 2000));
      recorder.tick();
      sharer.tick();
      await pumpEventQueue(times: 5);
    }
    expect(sent, isEmpty);
    await pass(5, speed: 8);
    expect(sent, isNotEmpty);
  });

  test('friends are told at once that the battery saver is on', () async {
    await pass(30, speed: 8);
    expect(savers.toSet(), {null});
    sent.clear();
    savers.clear();
    saver = true;
    await pass(1, speed: null);
    expect(sent, [31]);
    expect(savers, [true]);
    saver = false;
    await pass(20, speed: 8);
    expect(savers.last, isNull);
  });

  test('also with the last place there is, once, and when it did not arrive at first', () async {
    await pass(30, speed: 8);
    await pass(600, speed: null);
    savers.clear();
    saver = true;
    answer = () => http.Response('{}', 500);
    await pass(1, speed: null);
    expect(savers, [true]);
    answer = () => http.Response('{}', 200);
    await pass(600, speed: null);
    expect(savers, [true, true]);
  });

  test('a possible accident is told at once, and that it is over', () async {
    await pass(30, speed: 8);
    await pass(65, speed: 0);
    expect(accidents.toSet(), {null});
    sent.clear();
    accident = true;
    await pass(1, speed: 0);
    expect(sent, [96]);
    expect(accidents.last, true);
    accident = false;
    await pass(15, speed: 8);
    expect(accidents.last, isNull);
  });

  for (final minutes in [-60, -5, 5, 60]) {
    test('friends see me also with a phone clock $minutes minutes off', () async {
      wrong = Duration(minutes: minutes);
      await pass(60, speed: 8);
      expect(sent.length, inInclusiveRange(5, 7));
    });
  }

  test('a stored place is not where I am, however new it looks', () async {
    await pass(20, speed: 8);
    recorder.dispose();
    sent.clear();
    startRecorder();
    expect(recorder.last, isNotNull);
    await pass(30, speed: null);
    expect(sent, isEmpty);
    await pass(2, speed: 8);
    expect(sent, isNotEmpty);
  });

  test('a place from before a long silence of the GPS is not sent any more', () async {
    await pass(20, speed: 8);
    answer = () => http.Response('', 500);
    await pass(10, speed: 8);
    await pass(120, speed: null);
    sent.clear();
    await pass(60, speed: null);
    expect(sent, isEmpty);
  });

  test('sends at once when setting off after a stop', () async {
    await pass(130, speed: 0);
    expect(sent.length, lessThanOrEqualTo(4));
    final before = sent.length;
    await pass(3, speed: 6);
    expect(sent.length, before + 1);
  });

  test('a queue at a lift does not count as setting off', () async {
    await pass(60, speed: 0);
    sent.clear();
    for (var i = 0; i < 12; i++) {
      await pass(3, speed: 1);
      await pass(22, speed: 0);
    }
    expect(sent.length, lessThanOrEqualTo(8));
  });

  test('sends once a minute when the battery is low, whatever happens', () async {
    battery = 14;
    await pass(3, speed: 0);
    sent.clear();
    await pass(180, speed: 8);
    expect(sent.length, 3);
  });

  test('tries again within a quarter of a minute when reception comes back', () async {
    answer = () => http.Response(jsonEncode({'error': 'internal'}), 500);
    await pass(300, speed: 8);
    sent.clear();
    await pass(16, speed: 8);
    expect(sent.length, 1);
  });

  test('takes over a new end of the group, and stops only when the server says so', () async {
    final end = t0.add(const Duration(hours: 9));
    answer = () => http.Response(jsonEncode({'expiresAt': end.millisecondsSinceEpoch}), 200);
    await pass(5, speed: 8);
    expect(StoredMembership.read(db)!.group.expiresAt, end);
    answer = () => http.Response(jsonEncode({'error': 'unauthorized'}), 401);
    await pass(15, speed: 8);
    sent.clear();
    await pass(60, speed: 8);
    expect(sent, isEmpty);
  });
}
