import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ski_core/ski_core.dart';

import 'config.dart';
import 'follow_page.dart';
import 'groups.dart';
import 'invite_page.dart';
import 'lift_times.dart';
import 'rate_limit.dart';
import 'store.dart';
import 'web_files.dart';

const serverVersion = String.fromEnvironment('SKI_VERSION', defaultValue: 'dev');

typedef _Json = Map<String, Object?>;

class SkiServer {
  SkiServer(this.config, {WebFiles? web})
    : web = web ?? WebFiles.none,
      groups = GroupRegistry(maxGroups: config.maxGroups, maxMembers: config.maxMembers),
      _groupFile = JsonFile('${config.dataDir}/groups.json'),
      _liftFile = JsonFile('${config.dataDir}/lift-times.json', delay: const Duration(minutes: 1));

  static const _maxBody = 64 * 1024;

  final ServerConfig config;
  final WebFiles web;
  final GroupRegistry groups;
  final LiftTimeBook liftTimes = LiftTimeBook();
  final JsonFile _groupFile;
  final JsonFile _liftFile;

  late final HttpServer _http;
  late final Timer _sweeper;

  /// By group; the value says whose it is.
  final Map<String, Map<WebSocket, String>> _sockets = {};
  final Map<String, Timer> _broadcasts = {};

  /// Guessing invite or create codes has to stay slow; normal use never gets here.
  final _guesses = RateLimiter(burst: 20, refill: const Duration(seconds: 10));
  final _requests = RateLimiter(burst: 200, refill: const Duration(milliseconds: 200));

  int get port => _http.port;

  Future<void> start() async {
    Directory(config.dataDir).createSync(recursive: true);
    final savedGroups = _groupFile.read();
    if (savedGroups != null) groups.load((savedGroups as Map).cast());
    final savedTimes = _liftFile.read();
    if (savedTimes != null) liftTimes.load((savedTimes as Map).cast());

    groups
      ..onSave = (() => _groupFile.save(groups.toJson))
      ..onChanged = _broadcastSoon
      ..onRemoved = _endSocketsOf
      ..onEnded = _endSockets;

    _http = await HttpServer.bind(config.bind, config.port);
    _http
      ..serverHeader = null
      ..idleTimeout = const Duration(seconds: 75);
    _http.listen(_handle, onError: (Object e) => stderr.writeln('Connection error: $e'));
    _sweeper = Timer.periodic(const Duration(seconds: 30), (_) {
      groups.sweep();
      _guesses.sweep();
      _requests.sweep();
    });
  }

  Future<void> stop() async {
    _sweeper.cancel();
    for (final t in _broadcasts.values) {
      t.cancel();
    }
    for (final s in _sockets.values.expand((s) => s.keys).toList()) {
      unawaited(s.close(WebSocketStatus.goingAway));
    }
    await _http.close(force: true);
    _groupFile.close();
    _liftFile.close();
  }

  // ------------------------------------------------------------- requests

  Future<void> _handle(HttpRequest request) async {
    try {
      if (!_requests.allow(_clientOf(request))) throw _tooMany;
      await _route(request);
    } on ApiError catch (e) {
      await _send(request, e.status, {'error': e.code, 'message': e.message});
    } catch (e, stack) {
      // The path may hold an invite code, so only the kind of failure is logged.
      stderr.writeln('Internal error (${request.method}): ${e.runtimeType}\n$stack');
      await _send(request, 500, {'error': 'internal', 'message': 'Something went wrong.'});
    }
  }

  static const _tooMany = ApiError(429, 'too_many_requests', 'Too many requests, wait a minute.');
  static const _notFound = ApiError(404, 'not_found', 'Nothing here.');

  Future<void> _route(HttpRequest r) async {
    final path = r.uri.pathSegments.where((s) => s.isNotEmpty).toList();
    switch ((r.method, path)) {
      case ('GET', []):
        return _html(r, 200, homePage(config.name));
      case ('GET', ['healthz']):
        return _send(r, 200, {'ok': true});
      case ('GET', ['j', final code]):
        return _invitePage(r, code);
      case ('GET', ['f', final code]) when !web.isEmpty:
        return _followPage(r, code);
      case ('GET', ['web', final version, final name]):
        if (await web.send(r, version, name)) return;
        throw _notFound;
      case ('GET', ['.well-known', 'assetlinks.json']):
        return _send(r, 200, [
          {
            'relation': ['delegate_permission/common.handle_all_urls'],
            'target': {
              'namespace': 'android_app',
              'package_name': androidPackage,
              'sha256_cert_fingerprints': [config.appCertificate],
            },
          },
        ]);
      case ('GET', ['api', 'info']):
        return _send(r, 200, {
          'name': config.name,
          'serverVersion': serverVersion,
          'protocol': protocolVersion,
          'createCodeRequired': config.createCode.isNotEmpty,
        });
      case ('POST', ['api', 'groups']):
        return _create(r);
      case ('GET', ['api', 'invites', final code]):
        _limitGuesses(r);
        final g = groups.preview(code);
        return _send(r, 200, {
          'groupName': g.name,
          'memberCount': g.members.length,
          'expiresAt': g.expiresAt.millisecondsSinceEpoch,
        });
      case ('POST', ['api', 'join']):
        _limitGuesses(r);
        final body = await _body(r);
        final m = groups.join(
          code: _string(body, 'code', max: 32),
          memberName: _string(body, 'memberName'),
          color: _color(body)!,
          maxDifficulty: _difficulty(body) ?? Difficulty.advanced,
          follower: body['follower'] == true,
        );
        return _send(r, 200, m.toJson());
      case ('PATCH', ['api', 'group']):
        final caller = _caller(r);
        final body = await _body(r);
        final until = body['expiresAt'];
        if (until != null && until is! int) throw _bad('expiresAt must be a number.');
        final state = groups.updateGroup(
          caller,
          name: body.containsKey('name') ? _string(body, 'name') : null,
          expiresAt: until is int ? DateTime.fromMillisecondsSinceEpoch(until, isUtc: true) : null,
        );
        return _send(r, 200, state.toJson());
      case ('DELETE', ['api', 'group']):
        groups.endGroup(_caller(r));
        return _send(r, 200, {});
      case ('PATCH', ['api', 'members', final id]):
        final caller = _caller(r);
        final body = await _body(r);
        final admin = body['admin'], away = body['away'];
        if (admin is! bool && away is! bool) throw _bad('admin or away is missing.');
        if (admin is bool) groups.setAdmin(caller, id, admin);
        if (away is bool) groups.setAway(caller, id, away);
        return _send(r, 200, groups.state(caller).toJson());
      case ('DELETE', ['api', 'members', final id]):
        return _send(r, 200, groups.removeMember(_caller(r), id).toJson());
      case ('PUT', ['api', 'route']):
        final caller = _caller(r);
        final body = await _body(r);
        final name = _string(body, 'name', max: 80, allowEmpty: true);
        final startAt = body['startAt'];
        if (startAt != null && (startAt is! int || startAt.abs() > _lastMillis)) {
          throw _bad('startAt is not valid.');
        }
        final state = groups.setRoute(
          caller,
          name,
          _stops(body),
          startAt: startAt is int
              ? DateTime.fromMillisecondsSinceEpoch(startAt, isUtc: true)
              : null,
        );
        return _send(r, 200, state.toJson());
      case ('DELETE', ['api', 'route']):
        return _send(r, 200, groups.clearRoute(_caller(r)).toJson());
      case ('GET', ['api', 'group']):
        return _send(r, 200, groups.state(_caller(r)).toJson());
      case ('PATCH', ['api', 'me']):
        final caller = _caller(r);
        final body = await _body(r);
        final state = groups.updateMe(
          caller,
          name: body.containsKey('name') ? _string(body, 'name') : null,
          color: _color(body, required: false),
          paused: body['paused'] is bool ? body['paused'] as bool : null,
          away: body['away'] is bool ? body['away'] as bool : null,
          maxDifficulty: _difficulty(body),
        );
        return _send(r, 200, state.toJson());
      case ('POST', ['api', 'position']):
        final caller = _caller(r);
        groups.setPosition(caller, _position(await _body(r)));
        final expiresAt = groups.state(caller).expiresAt;
        return _send(r, 200, {'expiresAt': expiresAt.millisecondsSinceEpoch});
      case ('PUT', ['api', 'meet']):
        final caller = _caller(r);
        final body = await _body(r);
        final (lat, lon) = _latLon(body);
        final at = body['at'];
        final state = groups.setMeet(
          caller,
          lat,
          lon,
          _string(body, 'label', max: 80, allowEmpty: true),
          at is int ? DateTime.fromMillisecondsSinceEpoch(at, isUtc: true) : null,
        );
        return _send(r, 200, state.toJson());
      case ('DELETE', ['api', 'meet']):
        return _send(r, 200, groups.clearMeet(_caller(r)).toJson());
      case ('POST', ['api', 'leave']):
        groups.leave(_caller(r));
        return _send(r, 200, {});
      case ('POST', ['api', 'lift-times']):
        _caller(r);
        return _addLiftTimes(r, await _body(r));
      case ('POST', ['api', 'lift-times', 'query']):
        final ids = (await _body(r))['liftIds'];
        if (ids is! List || ids.length > 1000) throw _bad('liftIds must be a list of up to 1000.');
        return _send(r, 200, {
          'times': [
            for (final id in ids.whereType<String>())
              if (liftTimes.of(id) case final t?) t.toJson(),
          ],
        });
      case ('GET', ['api', 'ws']):
        return _openSocket(r);
      default:
        throw _notFound;
    }
  }

  Future<void> _create(HttpRequest r) async {
    _limitGuesses(r);
    final body = await _body(r);
    if (config.createCode.isNotEmpty && !_sameText(body['createCode'], config.createCode)) {
      throw const ApiError(
        403,
        'wrong_create_code',
        'Creating groups here needs the code of the server owner.',
      );
    }
    final expiresAt = body['expiresAt'];
    if (expiresAt is! int) throw _bad('expiresAt is missing.');
    final m = groups.create(
      groupName: _string(body, 'groupName'),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(expiresAt, isUtc: true),
      memberName: _string(body, 'memberName'),
      color: _color(body)!,
      maxDifficulty: _difficulty(body) ?? Difficulty.advanced,
    );
    return _send(r, 200, m.toJson());
  }

  Future<void> _addLiftTimes(HttpRequest r, _Json body) {
    final rides = body['rides'];
    if (rides is! List || rides.length > 200) throw _bad('rides must be a list of up to 200.');
    var changed = false;
    for (final ride in rides.whereType<Map<Object?, Object?>>()) {
      final id = ride['liftId'], seconds = ride['seconds'];
      if (id is String && seconds is num && seconds.isFinite) {
        changed = liftTimes.add(id, seconds.round()) || changed;
      }
    }
    if (changed) _liftFile.save(liftTimes.toJson);
    return _send(r, 200, {});
  }

  /// Android gets the app, all others follow in the browser. `?get` and `/f/` lead to the
  /// other one, also for tablets that claim to be a computer.
  Future<void> _invitePage(HttpRequest r, String code) async {
    final getApp = r.uri.queryParameters.containsKey('get');
    final android = (r.headers.value('user-agent') ?? '').contains('Android');
    if (!web.isEmpty && !android && !getApp) return _followPage(r, code);
    _limitGuesses(r);
    final group = _preview(code);
    if (group == null) return _html(r, 404, invalidInvitePage());
    final invite = Invite(server: _publicUrl(r), code: group.inviteCode);
    final page = getApp
        ? getAppPage(group: group, invite: invite, appUrl: config.appUrl)
        : invitePage(group: group, invite: invite, follow: !web.isEmpty);
    return _html(r, 200, page);
  }

  Future<void> _followPage(HttpRequest r, String code) {
    _limitGuesses(r);
    final group = _preview(code);
    final page = followPage(
      code: group?.inviteCode ?? code.trim().toUpperCase(),
      files: web,
      group: group,
    );
    return _write(r, group == null ? 404 : 200, ContentType.html, page, followHeaders);
  }

  GroupState? _preview(String code) {
    try {
      return groups.preview(code);
    } on ApiError {
      return null;
    }
  }

  Uri _publicUrl(HttpRequest r) {
    final configured = config.publicUrl;
    if (configured != null) return parseServer(configured.toString()) ?? configured;
    final scheme = r.headers.value('x-forwarded-proto') == 'https' ? 'https' : 'http';
    final host = r.headers.value('host') ?? 'localhost:$port';
    return parseServer('$scheme://$host') ?? Uri(scheme: 'http', host: 'localhost', port: port);
  }

  // ----------------------------------------------------------- websockets

  Future<void> _openSocket(HttpRequest r) async {
    final caller = _caller(r);
    if (!WebSocketTransformer.isUpgradeRequest(r)) throw _bad('Expected a WebSocket.');
    final socket = await WebSocketTransformer.upgrade(r)
      ..pingInterval = const Duration(seconds: 25);
    final all = _sockets.putIfAbsent(caller.groupId, () => {})..[socket] = caller.memberId;
    socket.add(_groupMessage(groups.state(caller)));
    void remove() {
      all.remove(socket);
      if (all.isEmpty) _sockets.remove(caller.groupId);
    }

    socket.listen((_) {}, onDone: remove, onError: (_) => remove(), cancelOnError: true);
  }

  static String _groupMessage(GroupState g) => jsonEncode({'type': 'group', 'group': g.toJson()});

  /// Bundles changes, so ten moving friends cause one message a second, not ten.
  void _broadcastSoon(String groupId) {
    if (!_sockets.containsKey(groupId) || _broadcasts.containsKey(groupId)) return;
    _broadcasts[groupId] = Timer(const Duration(seconds: 1), () {
      _broadcasts.remove(groupId);
      final state = groups.stateOf(groupId);
      if (state == null) return;
      final message = _groupMessage(state);
      for (final s in _sockets[groupId]?.keys ?? const <WebSocket>[]) {
        s.add(message);
      }
    });
  }

  void _endSockets(String groupId) {
    _broadcasts.remove(groupId)?.cancel();
    _sockets.remove(groupId)?.keys.toList().forEach(_sayGoodbye);
  }

  void _endSocketsOf(String groupId, String memberId) {
    final all = _sockets[groupId];
    if (all == null) return;
    for (final s in [
      for (final e in all.entries)
        if (e.value == memberId) e.key,
    ]) {
      all.remove(s);
      _sayGoodbye(s);
    }
  }

  static void _sayGoodbye(WebSocket s) {
    s.add(jsonEncode({'type': 'ended'}));
    unawaited(s.close(WebSocketStatus.normalClosure));
  }

  // -------------------------------------------------------------- helpers

  Caller _caller(HttpRequest r) {
    final header = r.headers.value('authorization') ?? '';
    final caller = header.startsWith('Bearer ') ? groups.authenticate(header.substring(7)) : null;
    return caller ??
        (throw const ApiError(401, 'unauthorized', 'You are not in this group any more.'));
  }

  void _limitGuesses(HttpRequest r) {
    if (!_guesses.allow(_clientOf(r))) throw _tooMany;
  }

  /// The address the reverse proxy saw. The header is only believed when the
  /// request comes from this machine, i.e. from the proxy.
  static String _clientOf(HttpRequest r) {
    final peer = r.connectionInfo?.remoteAddress;
    final forwarded = r.headers['x-forwarded-for']?.join(',');
    if (peer != null && peer.isLoopback && forwarded != null) {
      return forwarded.split(',').last.trim();
    }
    return peer?.address ?? '';
  }

  static ApiError _bad(String message) => ApiError(400, 'bad_request', message);

  Future<_Json> _body(HttpRequest r) async {
    const tooLarge = ApiError(413, 'too_large', 'The request is too large.');
    if (r.contentLength > _maxBody) throw tooLarge;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in r.timeout(const Duration(seconds: 20))) {
      bytes.add(chunk);
      if (bytes.length > _maxBody) throw tooLarge;
    }
    try {
      return (jsonDecode(utf8.decode(bytes.takeBytes())) as Map).cast<String, Object?>();
    } on Object {
      throw _bad('The request is not valid JSON.');
    }
  }

  static final _control = RegExp(r'[\x00-\x1f\x7f\u200e\u200f\u202a-\u202e\u2066-\u2069]');

  static String _string(_Json body, String key, {int max = 40, bool allowEmpty = false}) {
    final v = body[key];
    if (v is! String) throw _bad('$key is missing.');
    final clean = v.replaceAll(_control, ' ').trim();
    if (clean.isEmpty && !allowEmpty) throw _bad('$key is empty.');
    return clean.runes.length <= max ? clean : String.fromCharCodes(clean.runes.take(max)).trim();
  }

  static int? _color(_Json body, {bool required = true}) {
    final v = body['color'];
    if (v == null && !required) return null;
    if (v is! int || v < 0 || v > 0xFFFFFF) throw _bad('color must be 0xRRGGBB as a number.');
    return v;
  }

  static Difficulty? _difficulty(_Json body) {
    final v = body['maxDifficulty'];
    return v is String ? Difficulty.parse(v) : null;
  }

  static (double, double) _latLon(_Json body) {
    final lat = body['lat'], lon = body['lon'];
    if (lat is! num || lon is! num || lat.abs() > 90 || lon.abs() > 180) {
      throw _bad('lat and lon are missing or out of range.');
    }
    return (lat.toDouble(), lon.toDouble());
  }

  /// Later ones are no [DateTime].
  static const _lastMillis = 8640000000000000;

  static List<RouteStop> _stops(_Json body) {
    final stops = body['stops'];
    if (stops is! List || stops.isEmpty || stops.length > maxRouteStops) {
      throw _bad('stops must be a list of 1 to $maxRouteStops.');
    }
    return [
      for (final raw in stops)
        if (raw case final Map<Object?, Object?> raw)
          _stop(raw.cast())
        else
          throw _bad('Bad stop.'),
    ];
  }

  static RouteStop _stop(_Json stop) {
    final (lat, lon) = _latLon(stop);
    final id = stop['featureId'];
    if (id != null && (id is! String || id.length > 64)) throw _bad('featureId is not valid.');
    return RouteStop(
      lat: lat,
      lon: lon,
      label: _string(stop, 'label', max: 80, allowEmpty: true),
      featureId: id as String?,
    );
  }

  static LivePosition _position(_Json body) {
    _latLon(body);
    try {
      final p = LivePosition.fromJson(body);
      final a = p.activity;
      if ((a?.featureId?.length ?? 0) > 64 || (a?.featureName?.length ?? 0) > 120) {
        throw _bad('activity is too long.');
      }
      return p;
    } on TypeError {
      throw _bad('The position is not valid.');
    }
  }

  /// Compares without giving away through timing how much of a guess was right.
  static bool _sameText(Object? given, String expected) {
    if (given is! String) return false;
    final a = utf8.encode(given.trim()), b = utf8.encode(expected);
    var diff = a.length ^ b.length;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i % b.length];
    }
    return diff == 0;
  }

  static Future<void> _send(HttpRequest r, int status, Object body) => _write(
    r,
    status,
    ContentType.json,
    jsonEncode(body),
    const {'x-content-type-options': 'nosniff'},
  );

  static Future<void> _html(HttpRequest r, int status, String page) =>
      _write(r, status, ContentType.html, page, pageHeaders);

  static Future<void> _write(
    HttpRequest r,
    int status,
    ContentType type,
    String text,
    Map<String, String> headers,
  ) async {
    final response = r.response;
    try {
      response.statusCode = status;
      response.headers.contentType = type;
      response.headers.set('cache-control', 'no-store');
      headers.forEach(response.headers.set);
      response.write(text);
      await response.close();
    } on Object {
      // The phone went away before the answer was sent; nothing to do.
    }
  }
}
