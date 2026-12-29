import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/server.dart';
import 'package:ski_together_server/src/live_socket.dart';
import 'package:test/test.dart';

/// What somebody with bad intentions may try on a server that is open to everybody.
void main() {
  late Directory dir;
  late SkiServer server;
  final http = HttpClient();

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ski-hostile');
    server = SkiServer(ServerConfig(port: 0, dataDir: dir.path));
    await server.start();
  });
  tearDown(() async {
    await server.stop();
    dir.deleteSync(recursive: true);
  });

  Future<(int, Map<String, Object?>)> call(
    String method,
    String path, {
    Object? body,
    String? token,
    String from = '1.1.1.1',
  }) async {
    final r = await http.openUrl(method, Uri.parse('http://127.0.0.1:${server.port}$path'));
    r.headers.set('x-forwarded-for', from);
    if (token != null) r.headers.set('authorization', 'Bearer $token');
    if (body != null) r.write(body is String ? body : jsonEncode(body));
    final response = await r.close();
    final text = await utf8.decodeStream(response);
    return (response.statusCode, jsonDecode(text) as Map<String, Object?>);
  }

  int inHours(int h) => DateTime.now().add(Duration(hours: h)).millisecondsSinceEpoch;

  Future<(int, Map<String, Object?>)> tryCreate({String from = '1.1.1.1', int? expiresAt}) => call(
    'POST',
    '/api/groups',
    from: from,
    body: {
      'groupName': 'Group',
      'memberName': 'Anna',
      'color': 1,
      'expiresAt': expiresAt ?? inHours(8),
    },
  );

  Future<Membership> create() async => Membership.fromJson((await tryCreate()).$2);

  Future<Membership> join(String code) async {
    final (_, json) = await call(
      'POST',
      '/api/join',
      body: {'code': code, 'memberName': 'Ben', 'color': 2},
    );
    return Membership.fromJson(json);
  }

  Future<WebSocket> listen(Membership m, {String from = '1.1.1.1'}) => WebSocket.connect(
    'ws://127.0.0.1:${server.port}/api/ws',
    headers: {'authorization': 'Bearer ${m.token}', 'x-forwarded-for': from},
  );

  test('numbers that are not finite are refused', () async {
    final anna = await create();
    final socket = await listen(anna);
    final messages = StreamIterator(socket);
    await messages.moveNext();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final key in ['speed', 'ele', 'accuracy', 'battery', 'pace']) {
      final body = '{"lat": 47, "lon": 10, "time": $now, "$key": 1e999}';
      expect((await call('POST', '/api/position', token: anna.token, body: body)).$1, 400);
    }
    final good = {'lat': 47, 'lon': 10, 'time': now, 'speed': 3.5};
    expect((await call('POST', '/api/position', token: anna.token, body: good)).$1, 200);
    await messages.moveNext();
    expect(messages.current, contains('3.5'));
    await socket.close();
  });

  test('impossible times and paths are the fault of whoever sends them', () async {
    final anna = await create();
    const never = 1 << 60;
    Future<int> status(String method, String path, [Object? body]) async =>
        (await call(method, path, token: anna.token, body: body)).$1;
    const place = {'lat': 47, 'lon': 10, 'label': ''};
    expect(await status('PUT', '/api/meet', {...place, 'at': never}), 400);
    expect(await status('PATCH', '/api/group', {'expiresAt': never}), 400);
    expect(await status('POST', '/api/position', {...place, 'time': never}), 400);
    expect((await tryCreate(expiresAt: never)).$1, 400);
    expect(await status('GET', '/api/invites/%ff'), 400);
  });

  /// Sends all but the last byte, lets [meanwhile] happen, then sends the rest.
  Future<String> slowly(
    String method,
    String path,
    String token,
    Object body,
    Future<void> Function() meanwhile,
  ) async {
    final bytes = utf8.encode(jsonEncode(body));
    final socket = await Socket.connect('127.0.0.1', server.port);
    socket
      ..write('$method $path HTTP/1.1\r\nhost: x\r\nconnection: close\r\n')
      ..write('authorization: Bearer $token\r\ncontent-length: ${bytes.length}\r\n\r\n')
      ..add(bytes.sublist(0, bytes.length - 1));
    await socket.flush();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await meanwhile();
    socket.add(bytes.sublist(bytes.length - 1));
    final answer = await utf8.decodeStream(socket);
    socket.destroy();
    return answer;
  }

  test('a request begun before somebody was removed tells them nothing', () async {
    final anna = await create();
    final ben = await join(anna.group.inviteCode);
    final promote = {'admin': true};
    await call('PATCH', '/api/members/${ben.memberId}', token: anna.token, body: promote);
    final answer = await slowly('PATCH', '/api/group', ben.token, {'name': 'Mine now'}, () async {
      final (status, _) = await call('DELETE', '/api/members/${ben.memberId}', token: anna.token);
      expect(status, 200);
    });
    expect(answer, startsWith('HTTP/1.1 401'));
    final (_, state) = await call('GET', '/api/group', token: anna.token);
    expect(state['name'], 'Group');
    expect(answer, isNot(contains(state['inviteCode'])));
  });

  test('one address can not take the room for all groups', () async {
    final statuses = [for (var i = 0; i < 12; i++) (await tryCreate()).$1];
    expect(statuses, [...List.filled(10, 200), 429, 429]);
    expect((await tryCreate(from: '2.2.2.2')).$1, 200);
  });

  test('a network counts as one address with IPv6', () {
    expect(clientKey('2001:db8:1:2:3::4'), clientKey('2001:db8:1:2:ffff::1'));
    expect(clientKey('2001:db8:1:2::1'), isNot(clientKey('2001:db8:1:3::1')));
    expect(clientKey('::ffff:1.2.3.4'), '1.2.3.4');
    expect(clientKey('1.2.3.4'), '1.2.3.4');
  });

  /// A WebSocket without anything that behaves well on this side.
  Future<Socket> openRaw(int port, [String token = '']) async {
    final socket = await Socket.connect('127.0.0.1', port);
    socket.write(
      'GET /api/ws HTTP/1.1\r\nhost: x\r\nauthorization: Bearer $token\r\n'
      'connection: Upgrade\r\nupgrade: websocket\r\n'
      'sec-websocket-version: 13\r\nsec-websocket-key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n',
    );
    return socket;
  }

  group('on a WebSocket', () {
    test('messages end the connection, pings do not', () async {
      final anna = await create();
      for (final compression in [
        CompressionOptions.compressionDefault,
        CompressionOptions.compressionOff,
      ]) {
        final socket = await WebSocket.connect(
          'ws://127.0.0.1:${server.port}/api/ws',
          headers: {'authorization': 'Bearer ${anna.token}'},
          compression: compression,
        )..pingInterval = const Duration(milliseconds: 100);
        var ended = false;
        final done = socket.listen((_) {}, onDone: () => ended = true).asFuture<void>();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(ended, isFalse);
        socket.add('hello');
        await done.timeout(const Duration(seconds: 5));
      }
    });

    test('a flood of pings ends the connection', () async {
      final anna = await create();
      final socket = await openRaw(server.port, anna.token);
      final done = socket.drain<void>().catchError((_) {});
      final ping = Uint8List.fromList([0x89, 0x80, 0, 0, 0, 0]);
      for (var i = 0; i < 1000; i++) {
        socket.add(ping);
      }
      await done.timeout(const Duration(seconds: 5));
      socket.destroy();
    });

    test('three per person: a new one replaces the oldest', () async {
      final anna = await create();
      final sockets = [for (var i = 0; i < 4; i++) await listen(anna)];
      final closed = List.filled(4, false);
      for (final (i, s) in sockets.indexed) {
        s.listen((_) {}, onDone: () => closed[i] = true);
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(closed, [true, false, false, false]);
      for (final s in sockets) {
        await s.close();
      }
    });

    test('somebody who does not read is left behind, then dropped', () async {
      final web = await HttpServer.bind('127.0.0.1', 0);
      final upgraded = web.first.then(
        (r) => LiveSocket.upgrade(
          r,
          memberId: '',
          address: '',
          stuckAfter: const Duration(seconds: 1),
        ),
      );
      final phone = await openRaw(web.port);
      var received = 0;
      final reading = phone.listen((data) => received += data.length, onError: (_) {});
      final socket = await upgraded;
      reading.pause();
      final dropped = Completer<void>();
      socket.listen(onDone: () => dropped.isCompleted ? null : dropped.complete());
      final megabyte = 'x' * (1 << 20);
      for (var i = 0; i < 50; i++) {
        socket.send(megabyte);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await dropped.future.timeout(const Duration(seconds: 10));
      reading.resume();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(received, lessThan(20 << 20));
      phone.destroy();
      await web.close(force: true);
    });
  });

  test('a broken file is moved aside instead of stopping the server', () async {
    final other = Directory.systemTemp.createTempSync('ski-hostile');
    File('${other.path}/groups.json').writeAsStringSync('{"groups": [{"id": 5}]}');
    final second = SkiServer(ServerConfig(port: 0, dataDir: other.path));
    await second.start();
    expect(File('${other.path}/groups.json.damaged').existsSync(), isTrue);
    await second.stop();
    other.deleteSync(recursive: true);
  });
}
