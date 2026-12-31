import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/help_outbox.dart';
import 'package:skitogether/group/membership.dart';
import 'package:skitogether/recording/help_place.dart';
import 'package:skitogether/recording/position_sharer.dart';
import 'package:skitogether/recording/recorder.dart';

import 'helpers.dart';

/// A place [m] metres north of where the call came from.
GeoPoint north(double m) => GeoPoint(45 + m / 111195, 1);

void main() {
  late AppDb db;
  late DateTime clock;

  /// How far the clock of the phone is from the time of the GPS.
  late Duration wrong;
  late FakeGps gps;
  late Recorder recorder;
  late HelpOutbox help;
  late PositionSharer sharer;
  late HelpPlace place;

  /// The latitudes that friends got as positions.
  late List<Object?> shared;

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    clock = t0;
    gps = FakeGps();
    shared = [];
    StoredMembership(
      server: Uri.parse('https://ski.example'),
      memberId: 'a',
      token: 'token',
      group: GroupState(
        id: 'g',
        name: 'Crew',
        inviteCode: 'code',
        expiresAt: t0.add(const Duration(hours: 9)),
        members: const [],
      ),
    ).write(db);
    final client = MockClient((r) async {
      if (r.url.path == '/api/position') shared.add((jsonDecode(r.body) as Map)['lat']);
      return http.Response('{}', 200);
    });
    wrong = Duration.zero;
    recorder = Recorder(db: db, source: gps, now: () => clock.add(wrong))..sync();
    help = HelpOutbox(db: db, client: client, now: () => clock);
    sharer = PositionSharer(db: db, recorder: recorder, client: client, battery: () async => 80);
    place = HelpPlace(db: db, recorder: recorder, help: help, sharer: sharer);
  });

  Future<void> pass(int seconds, {GeoPoint? at, double accuracy = 5}) async {
    for (var i = 0; i < seconds; i++) {
      clock = clock.add(const Duration(seconds: 1));
      if (at != null) {
        gps.emit(TrackPoint(time: clock, lat: at.lat, lon: at.lon, accuracy: accuracy));
      }
      recorder.tick();
      sharer.tick();
      place.tick();
      await pumpEventQueue(times: 5);
    }
  }

  test('without a call the GPS stays off', () async {
    await pass(300);
    expect(gps.starts, 0);
  });

  test('friends get my place now and then, and nothing is recorded', () async {
    help.call(north(0), 5);
    await pass(10, at: north(10));
    expect(shared, [north(10).lat]);
    expect(gps.on, isFalse);
    // Too little to correct the call.
    expect(help.read()!.place!.lat, 45);

    await pass(130, at: north(80));
    expect(shared, [north(10).lat, north(80).lat]);
    expect(help.read()!.place!.lat, north(80).lat);
    expect(db.openSession(), isNull);
    expect(db.finishedSessions(), isEmpty);
  });

  test('a call without a place gets it once the phone knows', () async {
    help.call(null, null);
    await pass(100);
    expect((gps.on, help.read()!.place), (false, null));
    await pass(40, at: north(0));
    expect(help.read()!.place, isNotNull);
  });

  test('without a good fix a rough place is better than none', () async {
    help.call(null, null);
    await pass(50, at: north(300), accuracy: 700);
    expect(help.read()!.place, isNull);
    await pass(5, at: north(200), accuracy: 400);
    await pass(10, at: north(300), accuracy: 700);
    expect(help.read()!.place!.lat, north(200).lat);
    expect(shared, [north(200).lat]);

    // The next look finds nothing that says more.
    await pass(120, at: north(500), accuracy: 400);
    expect((help.read()!.place!.lat, shared.length), (north(200).lat, 1));
    await pass(120, at: north(500));
    expect((help.read()!.place!.lat, shared.length), (north(500).lat, 2));
  });

  test('who is never found is looked for less often', () async {
    help.call(null, null);
    await pass(3600);
    expect(gps.starts, inInclusiveRange(9, 11));
    await pass(600, at: north(0));
    expect(help.read()!.place, isNotNull);
    final before = gps.starts;
    await pass(600, at: north(0));
    expect(gps.starts - before, inInclusiveRange(4, 5));
  });

  test('a call that is over stays so while the GPS is looking', () async {
    help.call(north(0), 5);
    await pass(10);
    expect(gps.on, isTrue);
    help.end();
    await pass(200, at: north(500));
    expect(shared, isEmpty);
    expect(help.read()?.ended ?? true, isTrue);
    expect(gps.on, isFalse);
  });

  test('goes on while the recording is paused, and leaves a running one to itself', () async {
    final session = db.createSession(name: 'Day', start: t0);
    recorder.sync();
    help.call(north(0), 5);
    await pass(10, at: north(50));
    expect(help.read()!.place!.lat, 45);
    recorder.pause();
    final paused = db.points(session.key).length;
    await pass(130, at: north(90));
    expect(db.points(session.key).length, paused);
    expect(shared, contains(north(90).lat));
    expect(help.read()!.place!.lat, north(90).lat);
  });

  test('the call says where I am also when the clock of the phone is wrong', () async {
    wrong = const Duration(minutes: -5);
    StoredMembership.read(db)!.copyWith(sharingPaused: true).write(db);
    db.createSession(name: 'Day', start: t0);
    recorder.sync();
    help.call(north(0), 5);
    await pass(10, at: north(100));
    expect(help.read()!.place!.lat, north(100).lat);
    // An old place does not correct the newer one of a new call.
    await pass(60);
    help.call(north(500), 5);
    await pass(130);
    expect(help.read()!.place!.lat, north(500).lat);
  });

  test('without sharing only the call says where I am', () async {
    StoredMembership.read(db)!.copyWith(sharingPaused: true).write(db);
    db.createSession(name: 'Day', start: t0);
    recorder.sync();
    help.call(north(0), 5);
    await pass(10, at: north(100));
    expect(help.read()!.place!.lat, north(100).lat);
    recorder.pause();
    await pass(130, at: north(200));
    expect(help.read()!.place!.lat, north(200).lat);
    expect(shared, isEmpty);
  });
}
