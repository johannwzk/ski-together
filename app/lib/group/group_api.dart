import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';

/// How long to wait for an answer. Slow reception needs seconds, but a request
/// sent into nothing must not keep the next one waiting for long.
const answerLimit = Duration(seconds: 12);

/// Gives up connecting too, which cannot be aborted otherwise.
http.Client phoneClient() => IOClient(HttpClient()..connectionTimeout = answerLimit);

/// The calls of docs/PROTOCOL.md. Every failure is a [GroupException].
class GroupApi {
  GroupApi(this.server, {required this.client, this.token, this.patience = answerLimit});

  final Uri server;
  final http.Client client;
  final String? token;
  final Duration patience;

  Uri url(String path) => server.replace(path: '${server.path}$path');

  Map<String, String> get authHeaders => {
    if (token != null) HttpHeaders.authorizationHeader: 'Bearer $token',
  };

  Future<Map<String, Object?>> send(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    checkAddress(server);
    final http.Response response;
    // Closes the connection as well: after a gap in reception it is dead, and
    // on a slow network given up requests would pile up.
    final giveUp = Completer<void>();
    try {
      final request = http.AbortableRequest(method, url(path), abortTrigger: giveUp.future)
        // An invite must not lead the token to some other server.
        ..followRedirects = false
        ..headers.addAll(authHeaders);
      if (body != null) {
        request.headers['content-type'] = 'application/json';
        request.bodyBytes = utf8.encode(jsonEncode(body));
      }
      response = await client.send(request).then(http.Response.fromStream).timeout(patience);
    } on HandshakeException {
      throw const GroupException('not_a_server', 'The secure connection failed');
    } catch (_) {
      giveUp.complete();
      throw const GroupException('offline');
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200 && json is Map<String, Object?>) return json;
    if (json is Map && json['error'] is String) {
      throw GroupException(json['error'] as String, json['message'] as String?);
    }
    // A proxy in front of a server that is just restarting.
    if (response.statusCode >= 502 && response.statusCode <= 504) {
      throw const GroupException('offline');
    }
    throw const GroupException('not_a_server');
  }

  Future<ServerInfo> info() async {
    final j = await send('GET', '/api/info');
    final protocol = j['protocol'];
    if (protocol is! int) throw const GroupException('not_a_server');
    if (protocol != protocolVersion) throw const GroupException('incompatible');
    return ServerInfo(
      name: j['name'] as String? ?? server.host,
      createCodeRequired: j['createCodeRequired'] as bool? ?? false,
    );
  }

  Future<GroupState> group() async => GroupState.fromJson(await send('GET', '/api/group'));

  /// Returns when the group ends as of now, and a number that changes when a phone
  /// in a pocket has something to look at. Older servers don't say.
  Future<({DateTime? expiresAt, int? news})> sendPosition(LivePosition position) async {
    final j = await send('POST', '/api/position', body: position.toJson());
    return (
      expiresAt: switch (j['expiresAt']) {
        final int at => DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
        _ => null,
      },
      news: switch (j['news']) {
        final int n => n,
        _ => null,
      },
    );
  }

  Future<void> sendLiftRides(Iterable<({String liftId, int seconds})> rides) => send(
    'POST',
    '/api/lift-times',
    body: {
      'rides': [
        for (final r in rides) {'liftId': r.liftId, 'seconds': r.seconds},
      ],
    },
  );

  Future<List<LiftTime>> liftTimes(List<String> liftIds) async {
    final j = await send('POST', '/api/lift-times/query', body: {'liftIds': liftIds});
    return [for (final t in j['times']! as List) LiftTime.fromJson((t as Map).cast())];
  }
}

/// Unencrypted http is only for a server at home, never across the internet.
void checkAddress(Uri server) {
  if (server.scheme == 'https' || isPrivateHost(server.host)) return;
  throw const GroupException('bad_request', 'Use https for servers on the internet');
}

bool isPrivateHost(String host) {
  if (host == 'localhost' || host.endsWith('.local') || host.endsWith('.lan')) return true;
  final ip = InternetAddress.tryParse(host);
  if (ip == null) return false;
  if (ip.isLoopback || ip.isLinkLocal) return true;
  final b = ip.rawAddress;
  if (ip.type == InternetAddressType.IPv6) return b[0] & 0xfe == 0xfc;
  return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168);
}
