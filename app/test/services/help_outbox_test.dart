import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/help_outbox.dart';
import 'package:skitogether/group/membership.dart';

import 'helpers.dart';

void main() {
  const here = GeoPoint(47, 10, 2000);
  final crew = GroupState(
    id: 'g',
    name: 'Crew',
    inviteCode: 'code',
    expiresAt: t0.add(const Duration(hours: 9)),
    members: const [Member(id: 'me', name: 'Alex', color: 1)],
  );
  late AppDb db;
  late DateTime clock;
  late HelpOutbox help;
  late bool reception;
  late List<(String, String, Map<String, Object?>?)> sent;

  /// Runs while a request is on its way.
  void Function()? onTheWay;

  HelpOutbox outbox() => HelpOutbox(
    db: db,
    now: () => clock,
    client: MockClient((r) async {
      if (!reception) throw http.ClientException('no reception');
      sent.add((
        r.method,
        r.url.pathSegments.last,
        r.body.isEmpty ? null : (jsonDecode(r.body) as Map).cast(),
      ));
      onTheWay?.call();
      return http.Response(jsonEncode(crew.toJson()), 200);
    }),
  );

  void enter(String token) => StoredMembership(
    server: Uri.parse('https://ski.example'),
    memberId: 'me',
    token: token,
    group: crew,
  ).write(db);

  setUp(() {
    db = openDb('${tempDir().path}/ski.db');
    clock = t0;
    reception = true;
    sent = [];
    onTheWay = null;
    enter('token');
    help = outbox();
  });

  test('waits for reception, also when somebody else sends it', () async {
    reception = false;
    help.call(here, 5);
    expect(await help.deliver(), isNull);
    expect((help.read()!.sentAt, help.pending), (null, true));

    clock = clock.add(const Duration(minutes: 3));
    reception = true;
    expect(await outbox().deliver(), isNotNull);
    expect((help.read()!.at, help.read()!.sentAt, help.pending), (t0, clock, false));
    expect(sent.single.$3, {
      'at': t0.millisecondsSinceEpoch,
      'lat': 47,
      'lon': 10,
      'ele': 2000,
      'accuracy': 5,
    });
    await help.deliver();
    expect(sent, hasLength(1));
  });

  test('a better place goes out under the same id, and a missing one keeps the last', () async {
    help.call(null, null);
    await help.deliver();
    help.call(here, 5);
    await help.deliver();
    help.call(null, null);
    await help.deliver();
    expect(sent.map((s) => s.$2).toSet(), hasLength(1));
    expect(sent.map((s) => s.$3!['lat']), [null, 47, 47]);
  });

  test('what changes on the way is sent as well', () async {
    help.call(here, 5);
    onTheWay = help.end;
    await help.deliver();
    expect((help.read()!.ended, help.pending), (true, true));
    onTheWay = null;
    await help.deliver();
    expect(sent.map((s) => s.$1), ['PUT', 'DELETE']);
    expect(help.read(), isNull);
  });

  test(
    'taking it back without reception still reaches the group, and a new call is a new one',
    () async {
      help.call(here, 5);
      await help.deliver();
      reception = false;
      help.end();
      await help.deliver();
      expect(help.read()!.ended, isTrue);
      reception = true;
      await help.deliver();
      help.call(here, 5);
      await help.deliver();
      expect(sent.map((s) => s.$1), ['PUT', 'DELETE', 'PUT']);
      expect(sent.last.$2, isNot(sent.first.$2));
    },
  );

  test('is over with the group and after half a day', () async {
    help.call(here, 5);
    enter('another');
    expect((help.read(), help.pending), (null, false));
    enter('token');
    expect(help.read(), isNotNull);
    clock = clock.add(const Duration(hours: 13));
    expect(help.read(), isNull);
    StoredMembership.clear(db);
    help.call(here, 5);
    expect(await help.deliver(), isNull);
    expect(sent, isEmpty);
  });

  group('what the server says', () {
    late HelpCall mine;

    GroupState says(HelpCall? call, {bool canMessage = true}) => GroupState(
      id: 'g',
      name: 'Crew',
      inviteCode: 'code',
      expiresAt: t0.add(const Duration(hours: 9)),
      canMessage: canMessage,
      members: [Member(id: 'me', name: 'Alex', color: 1, help: call)],
    );

    setUp(() async {
      help.call(here, 5);
      await help.deliver();
      mine = HelpCall(id: sent.single.$2, at: t0, place: here);
      clock = clock.add(const Duration(minutes: 2));
    });

    bool sendsAgainFor(GroupState group) {
      help.compare(group);
      return help.pending;
    }

    test('nothing to do while it has the call', () {
      expect(sendsAgainFor(says(mine)), isFalse);
    });

    test('a call without its place is sent again, with the same id', () async {
      expect(sendsAgainFor(says(HelpCall(id: mine.id, at: t0))), isTrue);
      await help.deliver();
      expect((sent.last.$2, sent.last.$3!['lat']), (mine.id, 47));
      // The answer to a question asked before that.
      expect(sendsAgainFor(says(HelpCall(id: mine.id, at: t0))), isFalse);
    });

    test('a call it does not know is sent again', () {
      expect(sendsAgainFor(says(null)), isTrue);
    });

    test('an old server is left alone', () {
      expect(sendsAgainFor(says(null, canMessage: false)), isFalse);
    });

    test('a call that is over is not sent again', () {
      help.end();
      help.compare(says(null));
      expect(help.read()!.ended, isTrue);
    });
  });

  test('out of the group the call is lost, once, until I put it away', () async {
    help.call(here, 5);
    expect(HelpOutbox.isOut(db, clock), isTrue);
    expect(help.lose('another'), isFalse);
    expect((help.lose('token'), help.lose('token')), (true, false));
    StoredMembership.clear(db);
    expect((help.read()!.lost, help.pending), (true, false));
    expect(HelpOutbox.isOut(db, clock), isFalse);
    help.end();
    expect(help.read(), isNull);
  });

  test('a call taken back is not lost', () {
    help.call(here, 5);
    help.end();
    expect(help.lose('token'), isFalse);
    expect(help.read(), isNull);
  });
}
