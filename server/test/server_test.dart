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

  Future<void> boot({String createCode = '', WebFiles? web}) async {
    final config = ServerConfig(port: 0, dataDir: dir.path, createCode: createCode);
    server = SkiServer(config, web: web);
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

  test('every answer tells the time, for browsers on a phone whose clock is wrong', () async {
    await boot();
    for (final path in ['/api/group', '/api/nothing']) {
      final r = await http.openUrl('GET', Uri.parse('http://127.0.0.1:${server.port}$path'));
      final response = await r.close();
      await response.drain<void>();
      final time = int.parse(response.headers.value('server-time')!);
      expect(DateTime.now().millisecondsSinceEpoch - time, inInclusiveRange(0, 5000));
    }
  });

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

  test('messages and calls for help', () async {
    final anna = await create();
    final ben = await join(anna.group.inviteCode, 'Ben');
    const place = {'lat': 47.0, 'lon': 10.5, 'ele': 2000};
    final at = DateTime.now().millisecondsSinceEpoch - 1000;
    Future<int> news() async =>
        (await call('POST', '/api/position', token: anna.token, body: position())).$2['news']!
            as int;
    final before = await news();

    var (status, json) = await call(
      'PUT',
      '/api/me/message',
      token: ben.token,
      body: {'kind': 'comeToMe', ...place},
    );
    expect(status, 200);
    expect(GroupState.fromJson(json).members.last.message!.place, const GeoPoint(47, 10.5, 2000));
    expect(await news(), greaterThan(before));

    (status, json) = await call(
      'PUT',
      '/api/me/help/abc',
      token: ben.token,
      body: {...place, 'at': at, 'accuracy': 12},
    );
    expect(status, 200);
    expect(GroupState.fromJson(json).members.last.help!.at.millisecondsSinceEpoch, at);

    (_, json) = await call('DELETE', '/api/me/help/abc', token: ben.token);
    expect(GroupState.fromJson(json).members.last.help, isNull);
    (_, json) = await call('DELETE', '/api/me/message', token: ben.token);
    expect(GroupState.fromJson(json).members.last.message, isNull);

    Future<int> refused(String path, Json body) async =>
        (await call('PUT', path, token: ben.token, body: body)).$1;
    expect(await refused('/api/me/message', {'kind': 'shout'}), 400);
    expect(await refused('/api/me/message', {'kind': 'waiting', 'lat': 'x', 'lon': 1}), 400);
    expect(await refused('/api/me/help/abc', {...place}), 400);
    expect(await refused('/api/me/help/${'a' * 40}', {'at': at}), 404);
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
      ('PUT', '/api/me/message'),
      ('DELETE', '/api/me/message'),
      ('PUT', '/api/me/help/a'),
      ('DELETE', '/api/me/help/a'),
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
    expect(page, contains('intent://join?server=https%3A%2F%2Fski.example.org&amp;code='));
    expect(page, contains('data-copy="https://ski.example.org/j/${anna.group.inviteCode}"'));
    expect((await raw('GET', '/j/NOPE')).$1, 404);
  });

  test('without the app, Join explains how to get it before anything is downloaded', () async {
    final path = '/j/${(await create()).group.inviteCode}';
    const headers = {'x-forwarded-proto': 'https', 'host': 'ski.example.org'};
    final (_, page) = await raw('GET', path, headers: headers);
    expect(
      page,
      contains(
        'browser_fallback_url=https%3A%2F%2Fski.example.org${Uri.encodeComponent(path)}%3Fget;',
      ),
    );
    expect(page, isNot(contains('.apk')));

    final (status, steps) = await raw('GET', '$path?get', headers: headers);
    expect(status, 200);
    expect(steps, contains('data-copy="https://ski.example.org$path" href="https://github.com/'));
    expect(steps, contains('skitogether://join?server=https%3A%2F%2Fski.example.org&amp;code='));
    expect(steps, contains('Auto Blocker'));
    expect((await raw('GET', '/j/NOPE?get')).$1, 404);
  });

  test('pages speak the language of the visitor, and names stay escaped', () async {
    final path = '/j/${(await create()).group.inviteCode}';
    for (final (language, join, steps) in [
      ('de', 'Powder &lt;b&gt;crew&lt;/b&gt; beitreten', '<b>Trotzdem herunterladen</b>'),
      ('fr', 'Rejoindre Powder &lt;b&gt;crew&lt;/b&gt;', '<b>Télécharger quand même</b>'),
      ('it', 'Unisciti a Powder &lt;b&gt;crew&lt;/b&gt;', '<b>Scarica comunque</b>'),
      ('nl', 'Meedoen met Powder &lt;b&gt;crew&lt;/b&gt;', '<b>Toch downloaden</b>'),
      ('sv', 'Join Powder &lt;b&gt;crew&lt;/b&gt;', '<b>Download anyway</b>'),
    ]) {
      final headers = {'accept-language': '$language-XX,$language;q=0.9,en;q=0.5'};
      final (_, page) = await raw('GET', path, headers: headers);
      expect(page, contains('<h1>$join</h1>'));
      expect(page, contains('<html lang="${language == 'sv' ? 'en' : language}">'));
      final (_, help) = await raw('GET', '$path?get', headers: headers);
      expect(help, contains(steps));
      expect(help, isNot(contains('*')));
      expect(help, isNot(contains('<b>crew')));
    }
  });

  group('following in the browser', () {
    const iPhone = {'user-agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)'};
    const android = {'user-agent': 'Mozilla/5.0 (Linux; Android 15; Pixel 9)'};
    final web = WebFiles({'main.js': base64.encode(gzip.encode(utf8.encode('start();')))});

    setUp(() async {
      await server.stop();
      await boot(web: web);
    });

    test('is the main thing except on Android', () async {
      final code = (await create()).group.inviteCode;
      final (status, page) = await raw('GET', '/j/$code', headers: iPhone);
      expect(status, 200);
      expect(page, contains('Follow in the browser</button>'));
      expect(page, contains('Join Powder &lt;b&gt;crew'));
      expect(page, contains('src="${web.base}main.js"'));

      final (_, app) = await raw('GET', '/j/$code', headers: android);
      expect(app, contains('intent://join'));
      expect(app, contains('href="/f/$code"'));
      expect((await raw('GET', '/f/$code', headers: android)).$2, page);
      expect((await raw('GET', '/j/$code?get', headers: iPhone)).$2, contains('Get the app'));

      final (_, german) = await raw(
        'GET',
        '/j/$code',
        headers: {...iPhone, 'accept-language': 'de-DE,de;q=0.9'},
      );
      expect(german, contains('<html lang="de" data-code="$code"'));
      expect(german, contains('Im Browser folgen</button>'));
    });

    test('a follower may share a position and take it back', () async {
      final anna = await create();
      final (_, joined) = await call(
        'POST',
        '/api/join',
        body: {'code': anna.group.inviteCode, 'memberName': 'Ben', 'color': 1, 'follower': true},
      );
      final token = Membership.fromJson(joined).token;
      Future<Member> ben() async {
        final (_, json) = await call('GET', '/api/group', token: anna.token);
        return GroupState.fromJson(json).members.last;
      }

      await call('POST', '/api/position', token: token, body: position());
      expect((await ben()).follower, isTrue);
      expect((await ben()).position, isNotNull);
      await call('PATCH', '/api/me', token: token, body: {'paused': true});
      expect((await ben()).position, isNull);
      await call('PATCH', '/api/me', token: token, body: {'paused': false});
      await call('POST', '/api/position', token: token, body: position());
      expect((await ben()).position, isNotNull);
    });

    test('a follower may say to be on the way to a call for help', () async {
      final anna = await create();
      final (_, joined) = await call(
        'POST',
        '/api/join',
        body: {'code': anna.group.inviteCode, 'memberName': 'Ben', 'color': 1, 'follower': true},
      );
      final token = Membership.fromJson(joined).token;
      final (status, _) = await call(
        'PUT',
        '/api/me/message',
        token: token,
        body: {'kind': 'onMyWay'},
      );
      expect(status, 200);
      final (_, json) = await call('GET', '/api/group', token: anna.token);
      final ben = GroupState.fromJson(json).members.last;
      expect(ben.message!.kind, MessageKind.onMyWay);
      expect(ben.follower, isTrue);
    });

    test('says that it did not work where the script does not run', () async {
      final code = (await create()).group.inviteCode;
      final (_, page) = await raw('GET', '/j/$code', headers: iPhone);
      expect(page, contains('data-failed="That did not work.'));
    });

    test('goes on for members when the invite is not valid any more', () async {
      final (status, page) = await raw('GET', '/j/old%22%3E', headers: iPhone);
      expect(status, 404);
      expect(page, contains('data-code="OLD&quot;&gt;"'));
      expect(page, contains('not valid any more'));
      expect(page, contains('main.js'));
    });

    test('serves its files zipped and for good', () async {
      Future<HttpClientResponse> get(String path, {bool zip = true}) async {
        final client = HttpClient()..autoUncompress = false;
        addTearDown(client.close);
        final r = await client.getUrl(Uri.parse('http://127.0.0.1:${server.port}$path'));
        if (!zip) r.headers.removeAll('accept-encoding');
        return r.close();
      }

      final zipped = await get('${web.base}main.js');
      expect(zipped.headers.value('content-encoding'), 'gzip');
      expect(zipped.headers.value('cache-control'), contains('immutable'));
      expect(zipped.headers.contentType?.mimeType, 'text/javascript');
      expect(await utf8.decodeStream(zipped.transform(gzip.decoder)), 'start();');

      final plain = await get('${web.base}main.js', zip: false);
      expect(plain.headers.value('content-encoding'), isNull);
      expect(await utf8.decodeStream(plain), 'start();');

      for (final path in ['${web.base}nope.js', '/web/old/main.js', '/web/main.js']) {
        final missing = await get(path);
        expect(missing.statusCode, 404, reason: path);
        await missing.drain<void>();
      }
    });

    test('is not offered by a server built without it', () async {
      await server.stop();
      await boot();
      final code = (await create()).group.inviteCode;
      expect((await raw('GET', '/j/$code', headers: iPhone)).$2, isNot(contains('/f/')));
      expect((await raw('GET', '/f/$code')).$1, 404);
    });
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
    final soon = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch;
    Future<int> startingAt(Object at) => put({
      'name': 'Tour',
      'stops': [stop],
      'startAt': at,
    });
    expect(await startingAt(soon), 200);
    final (_, state) = await call('GET', '/api/group', token: anna.token);
    expect((state['route'] as Map)['startAt'], soon);
    expect(await startingAt('9:00'), 400);
    expect(await startingAt(1 << 62), 400);
    expect(await startingAt(soon + const Duration(days: 30).inMilliseconds), 400);
    expect(await put({'name': 'Tour', 'stops': <Object>[]}), 400);
    expect(await put({'name': 'Tour', 'stops': List.filled(maxRouteStops + 1, stop)}), 400);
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

  group('a route for some', () {
    late Membership anna, ben, cleo;
    const stop = {'lat': 47.0, 'lon': 10.4, 'label': 'Sonnenlift', 'featureId': 'w1'};

    setUp(() async {
      anna = await create();
      ben = await join(anna.group.inviteCode, 'Ben');
      cleo = await join(anna.group.inviteCode, 'Cleo');
    });

    Future<int> put(String name, [Object? people]) async => (await call(
      'PUT',
      '/api/route',
      token: anna.token,
      body: {
        'name': name,
        'stops': [stop],
        'for': ?people,
      },
    )).$1;
    Future<Object?> routeOf(Membership m) async =>
        ((await call('GET', '/api/group', token: m.token)).$2['route'] as Map?)?['name'];

    test('reaches only them, also over the open connection', () async {
      final heard = <String, List<Object?>>{};
      for (final m in [ben, cleo]) {
        final socket = await WebSocket.connect(
          'ws://127.0.0.1:${server.port}/api/ws',
          headers: {'authorization': 'Bearer ${m.token}'},
        );
        addTearDown(socket.close);
        socket.listen((text) {
          final group = (jsonDecode(text as String) as Map)['group'] as Map?;
          (heard[m.memberId] ??= []).add((group?['route'] as Map?)?['name']);
        });
      }
      expect(await put('Hard', [anna.memberId, ben.memberId]), 200);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(heard[ben.memberId]!.last, 'Hard');
      expect(heard[cleo.memberId]!.toSet(), {null});
      expect(await routeOf(ben), 'Hard');
      expect(await routeOf(cleo), isNull);
    });

    test('an app up to 0.4.1 names nobody and shares with everybody', () async {
      expect(await put('Hard', [anna.memberId, ben.memberId]), 200);
      expect(await put('All'), 200);
      expect(await routeOf(ben), 'All');
      expect(await routeOf(cleo), 'All');
    });

    test('never goes to everybody when the names are wrong', () async {
      for (final bad in [
        <Object>[],
        'Ben',
        [1],
        {'a': 1},
      ]) {
        expect(await put('Hard', bad), 400);
      }
      expect(await put('Hard', ['somebody who left']), 404);
      expect(await routeOf(cleo), isNull);
    });
  });
}
