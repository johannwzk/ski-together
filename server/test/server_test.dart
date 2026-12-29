import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/server.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

void main() {
  late Directory dir;
  late SkiServer server;
  final http = HttpClient();

  Future<void> boot({String createCode = ''}) async {
    server = SkiServer(ServerConfig(port: 0, dataDir: dir.path, createCode: createCode));
    await server.start();
  }

  Future<(int, String)> raw(
    String method,
    String path, {
    Object? body,
    String? token,
    Map<String, String> headers = const {},
  }) async {
    final r = await http.openUrl(method, Uri.parse('http://127.0.0.1:${server.port}$path'));
    if (token != null) r.headers.set('authorization', 'Bearer $token');
    headers.forEach(r.headers.set);
    if (body != null) r.write(body is String ? body : jsonEncode(body));
    final response = await r.close();
    return (response.statusCode, await utf8.decodeStream(response));
  }

  Future<(int, Json)> call(String method, String path, {Object? body, String? token}) async {
    final (status, text) = await raw(method, path, body: body, token: token);
    return (status, jsonDecode(text) as Json);
  }

  int inHours(int h) => DateTime.now().add(Duration(hours: h)).millisecondsSinceEpoch;

  Future<Membership> create({String name = 'Anna', String? code}) async {
    final (status, json) = await call(
      'POST',
      '/api/groups',
      body: {
        'groupName': 'Powder <b>crew</b>',
        'memberName': name,
        'color': 0xff0000,
        'expiresAt': inHours(8),
        'createCode': ?code,
      },
    );
    expect(status, 200, reason: '$json');
    return Membership.fromJson(json);
  }

  Future<Membership> join(String code, String name) async {
    final (status, json) = await call(
      'POST',
      '/api/join',
      body: {'code': code, 'memberName': name, 'color': 0x00ff00, 'maxDifficulty': 'easy'},
    );
    expect(status, 200, reason: '$json');
    return Membership.fromJson(json);
  }

  Json position({DateTime? time}) => LivePosition(
    lat: 47.07,
    lon: 10.48,
    ele: 2100,
    time: time ?? DateTime.now().toUtc(),
    activity: const Activity(kind: ActivityKind.lift, featureId: 'abc', featureName: 'Lift'),
  ).toJson();

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ski-server');
    await boot();
  });
  tearDown(() async {
    await server.stop();
    dir.deleteSync(recursive: true);
  });
  tearDownAll(() => http.close(force: true));

  test('create, join, share a position, meet, leave', () async {
    final anna = await create();
    final ben = await join(anna.group.inviteCode.toLowerCase(), 'Ben');
    expect(ben.group.members.map((m) => m.name), ['Anna', 'Ben']);
    expect(ben.group.members.last.maxDifficulty, Difficulty.easy);

    expect((await call('POST', '/api/position', token: ben.token, body: position())).$1, 200);
    var (_, json) = await call('GET', '/api/group', token: anna.token);
    final seen = GroupState.fromJson(json).members.last.position!;
    expect(seen.lat, 47.07);
    expect(seen.activity!.featureName, 'Lift');

    (_, json) = await call(
      'PUT',
      '/api/meet',
      token: ben.token,
      body: {'lat': 47.0, 'lon': 10.5, 'label': 'Top station'},
    );
    expect(GroupState.fromJson(json).meet!.byMemberId, ben.memberId);
    (_, json) = await call('DELETE', '/api/meet', token: anna.token);
    expect(GroupState.fromJson(json).meet, isNull);

    await call('POST', '/api/leave', token: ben.token);
    expect((await call('GET', '/api/group', token: ben.token)).$1, 401);
    await call('POST', '/api/leave', token: anna.token);
    expect(server.groups.count, 0);
  });

  test('pausing removes the position at once and drops new ones', () async {
    final anna = await create();
    await call('POST', '/api/position', token: anna.token, body: position());
    var (_, json) = await call('PATCH', '/api/me', token: anna.token, body: {'paused': true});
    expect(GroupState.fromJson(json).members.single.position, isNull);
    await call('POST', '/api/position', token: anna.token, body: position());
    (_, json) = await call('GET', '/api/group', token: anna.token);
    expect(GroupState.fromJson(json).members.single.position, isNull);
  });

  test('an older position never replaces a newer one', () async {
    final anna = await create();
    final now = DateTime.now().toUtc();
    await call(
      'POST',
      '/api/position',
      token: anna.token,
      body: position(time: now),
    );
    await call(
      'POST',
      '/api/position',
      token: anna.token,
      body: position(time: now.subtract(const Duration(minutes: 5))),
    );
    final (_, json) = await call('GET', '/api/group', token: anna.token);
    expect(
      GroupState.fromJson(json).members.single.position!.time.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
    );
  });

  test('the create code is required when set', () async {
    await server.stop();
    await boot(createCode: 'schnee');
    expect((await call('GET', '/api/info')).$2['createCodeRequired'], true);
    for (final wrong in [null, '', 'schne', 'schneee', 'Schnee']) {
      final (status, json) = await call(
        'POST',
        '/api/groups',
        body: {
          'groupName': 'G',
          'memberName': 'A',
          'color': 1,
          'expiresAt': inHours(1),
          'createCode': wrong,
        },
      );
      expect((status, json['error']), (403, 'wrong_create_code'));
    }
    await create(code: 'schnee');
  });

  test('groups survive a restart, positions and tokens are not on disk', () async {
    final anna = await create();
    await call('POST', '/api/position', token: anna.token, body: position());
    await call(
      'POST',
      '/api/lift-times',
      token: anna.token,
      body: {
        'rides': [
          for (final s in [400, 420, 460, 5]) {'liftId': 'abc', 'seconds': s},
        ],
      },
    );
    await server.stop();

    final files = dir.listSync().whereType<File>().map((f) => f.readAsStringSync()).join();
    expect(files, isNot(contains('47.07')));
    expect(files, isNot(contains(anna.token)));

    await boot();
    final (status, json) = await call('GET', '/api/group', token: anna.token);
    expect(status, 200);
    expect(GroupState.fromJson(json).members.single.position, isNull);
    final (_, times) = await call(
      'POST',
      '/api/lift-times/query',
      body: {
        'liftIds': ['abc', 'unknown'],
      },
    );
    expect(times['times'], [
      {'liftId': 'abc', 'medianS': 420, 'count': 3},
    ]);
  });

  test('websocket: state at once, changes bundled, end announced', () async {
    final anna = await create();
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/api/ws',
      headers: {'authorization': 'Bearer ${anna.token}'},
    );
    final messages = StreamIterator(socket.map((m) => jsonDecode(m as String) as Json));
    await messages.moveNext();
    expect(messages.current['type'], 'group');

    final ben = await join(anna.group.inviteCode, 'Ben');
    for (var i = 0; i < 5; i++) {
      await call('POST', '/api/position', token: ben.token, body: position());
    }
    await messages.moveNext();
    final group = GroupState.fromJson(messages.current['group'] as Json);
    expect(group.members.last.position, isNotNull);

    await call('POST', '/api/leave', token: ben.token);
    await call('POST', '/api/leave', token: anna.token);
    await messages.moveNext();
    expect(messages.current['type'], 'ended');
    await messages.cancel();
  });

  test('websocket and calls need a valid token', () async {
    expect(
      WebSocket.connect(
        'ws://127.0.0.1:${server.port}/api/ws',
        headers: {'authorization': 'Bearer nope'},
      ),
      throwsA(isA<WebSocketException>()),
    );
    for (final (method, path) in [
      ('GET', '/api/group'),
      ('PATCH', '/api/me'),
      ('POST', '/api/position'),
      ('PUT', '/api/meet'),
      ('DELETE', '/api/meet'),
      ('POST', '/api/lift-times'),
    ]) {
      expect(
        (await call(method, path, body: method == 'GET' ? null : {})).$1,
        401,
        reason: '$method $path',
      );
    }
  });

  test('invite page escapes names and links to the app', () async {
    final anna = await create();
    final (status, page) = await raw(
      'GET',
      '/j/${anna.group.inviteCode}',
      headers: {'x-forwarded-proto': 'https', 'host': 'ski.example.org'},
    );
    expect(status, 200);
    expect(page, contains('Powder &lt;b&gt;crew'));
    expect(page, isNot(contains('<b>crew')));
    expect(page, contains('skitogether://join?server=https%3A%2F%2Fski.example.org&amp;code='));
    expect(page, contains('intent://join?server=https%3A%2F%2Fski.example.org&amp;code='));
    expect(page, contains('data-copy="https://ski.example.org/j/${anna.group.inviteCode}"'));
    expect((await raw('GET', '/j/NOPE')).$1, 404);
  });

  test('names the app that may open invite links', () async {
    final (status, body) = await raw('GET', '/.well-known/assetlinks.json');
    expect(status, 200);
    expect(body, contains('"package_name":"io.github.johannwzk.skitogether"'));
  });

  test('bad input is refused with a clear status', () async {
    final anna = await create();
    Future<int> post(String path, Object body) async =>
        (await raw('POST', path, token: anna.token, body: body)).$1;
    expect(await post('/api/position', 'not json'), 400);
    expect(await post('/api/position', {'lat': 95, 'lon': 0, 'time': 1}), 400);
    expect(await post('/api/position', {'lat': 45, 'lon': 0}), 400);
    expect(await post('/api/position', {'lat': 45, 'lon': 0, 'time': 'x'}), 400);
    expect(await post('/api/position', {'x': 'y' * 70000}), 413);
    expect(await post('/api/join', {'code': 'NOPE', 'memberName': 'x', 'color': 1}), 404);
    expect(await post('/api/groups', {'groupName': 'x', 'memberName': 'y', 'color': 1}), 400);
    expect((await raw('GET', '/api/nothing')).$1, 404);
  });

  test('guessing invite codes is slowed down', () async {
    final statuses = [for (var i = 0; i < 25; i++) (await raw('GET', '/api/invites/AAAA$i')).$1];
    expect(statuses.first, 404);
    expect(statuses.last, 429);
  });

  test('a removed person stops hearing from the group', () async {
    final anna = await create();
    final ben = await join(anna.group.inviteCode, 'Ben');
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/api/ws',
      headers: {'authorization': 'Bearer ${ben.token}'},
    );
    final messages = socket.map((m) => (jsonDecode(m as String) as Map)['type']).toList();
    final (status, _) = await call('DELETE', '/api/members/${ben.memberId}', token: anna.token);
    expect(status, 200);
    expect((await messages).last, 'ended');
    expect((await call('GET', '/api/group', token: ben.token)).$1, 401);
  });

  test('an admin shares a route, and bad stops are refused', () async {
    final anna = await create();
    Future<int> put(Object body) async =>
        (await call('PUT', '/api/route', token: anna.token, body: body)).$1;
    const stop = {'lat': 47.0, 'lon': 10.4, 'label': 'Medrigjochbahn', 'featureId': 'w1'};
    expect(
      await put({
        'name': 'Tour',
        'stops': [stop],
      }),
      200,
    );
    expect(await put({'name': 'Tour', 'stops': <Object>[]}), 400);
    expect(
      await put({
        'name': 'Tour',
        'stops': [1],
      }),
      400,
    );
    expect(
      await put({
        'name': 'Tour',
        'stops': [
          {'lat': 95, 'lon': 1, 'label': ''},
        ],
      }),
      400,
    );
  });
}
