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
import 'live_socket.dart';
import 'rate_limit.dart';
import 'store.dart';
import 'texts.dart';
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

  /// Time for a whole request, so that connections that never finish don't pile up.
  static const _requestTime = Duration(minutes: 1);

  /// Each open one takes about 250 KB. A whole hotel may share one address.
  static const _maxSockets = 500, _maxSocketsPerAddress = 100, _maxSocketsPerMember = 3;

  final ServerConfig config;
  final WebFiles web;
  final GroupRegistry groups;
  final LiftTimeBook liftTimes = LiftTimeBook();
  final JsonFile _groupFile;
  final JsonFile _liftFile;

  late final HttpServer _http;
  late final Timer _sweeper;

  /// By group, oldest first.
  final Map<String, Set<LiveSocket>> _sockets = {};
  final Map<String, Timer> _broadcasts = {};

  /// Guessing invite or create codes has to stay slow; normal use never gets here.
  final _guesses = RateLimiter(burst: 20, refill: const Duration(seconds: 10));
  final _requests = RateLimiter(burst: 200, refill: const Duration(milliseconds: 200));

  /// Without a code, so that nobody can take up the room for all groups alone.
  final _creations = RateLimiter(burst: 10, refill: const Duration(hours: 1));

  int get port => _http.port;

  Future<void> start() async {
    Directory(config.dataDir).createSync(recursive: true);
    _groupFile.load(groups.load);
    _liftFile.load(liftTimes.load);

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
      _creations.sweep();
    });
  }

  Future<void> stop() async {
    _sweeper.cancel();
    for (final t in _broadcasts.values) {
      t.cancel();
    }
    for (final s in _sockets.values.expand((s) => s).toList()) {
      s.end(null, WebSocketStatus.goingAway);
    }
    await _http.close(force: true);
    _groupFile.close();
    _liftFile.close();
  }

  // ------------------------------------------------------------- requests

  Future<void> _handle(HttpRequest request) async {
    request.response.deadline = _requestTime;
    try {
      if (!_requests.allow(_clientOf(request))) throw _tooMany;
      await _route(request);
    } on ApiError catch (e) {
      await _send(request, e.status, {'error': e.code, 'message': e.message});
    } on FormatException {
      // For example a path like /j/%ff.
      await _send(request, 400, {'error': 'bad_request', 'message': 'The request is not valid.'});
    } on IOException {
      // The connection broke before the request was complete.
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
        return _html(r, 200, homePage(_texts(r), config.name));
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
        final (caller, body) = await _callerAndBody(r);
        final state = groups.updateGroup(
          caller,
          name: body.containsKey('name') ? _string(body, 'name') : null,
          expiresAt: _time(body, 'expiresAt'),
        );
        return _send(r, 200, state.toJson());
      case ('DELETE', ['api', 'group']):
        groups.endGroup(_caller(r));
        return _send(r, 200, {});
      case ('PATCH', ['api', 'members', final id]):
        final (caller, body) = await _callerAndBody(r);
        final admin = body['admin'], away = body['away'];
        if (admin is! bool && away is! bool) throw _bad('admin or away is missing.');
        if (admin is bool) groups.setAdmin(caller, id, admin);
        if (away is bool) groups.setAway(caller, id, away);
        return _send(r, 200, groups.state(caller).toJson());
      case ('DELETE', ['api', 'members', final id]):
        return _send(r, 200, groups.removeMember(_caller(r), id).toJson());
      case ('PUT', ['api', 'route']):
        final (caller, body) = await _callerAndBody(r);
        final name = _string(body, 'name', max: 80, allowEmpty: true);
        final startAt = _time(body, 'startAt');
        final state = groups.setRoute(
          caller,
          name,
          _stops(body),
          startAt: startAt,
          people: _people(body),
        );
        return _send(r, 200, state.toJson());
      case ('DELETE', ['api', 'route']):
        return _send(r, 200, groups.clearRoute(_caller(r)).toJson());
      case ('GET', ['api', 'group']):
        return _send(r, 200, groups.state(_caller(r)).toJson());
      case ('PATCH', ['api', 'me']):
        final (caller, body) = await _callerAndBody(r);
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
        final (caller, body) = await _callerAndBody(r);
        groups.setPosition(caller, _position(body));
        final expiresAt = groups.state(caller).expiresAt;
        return _send(r, 200, {
          'expiresAt': expiresAt.millisecondsSinceEpoch,
          'news': groups.newsOf(caller),
        });
      case ('PUT', ['api', 'meet']):
        final (caller, body) = await _callerAndBody(r);
        final (lat, lon) = _latLon(body);
        final state = groups.setMeet(
          caller,
          lat,
          lon,
          _string(body, 'label', max: 80, allowEmpty: true),
          _time(body, 'at'),
        );
        return _send(r, 200, state.toJson());
      case ('DELETE', ['api', 'meet']):
        return _send(r, 200, groups.clearMeet(_caller(r)).toJson());
      case ('PUT', ['api', 'me', 'message']):
        final (caller, body) = await _callerAndBody(r);
        final kind = MessageKind.values.asNameMap()[body['kind']];
        if (kind == null) throw _bad('kind is not known.');
        return _send(r, 200, groups.sendMessage(caller, kind, _place(body)).toJson());
      case ('DELETE', ['api', 'me', 'message']):
        return _send(r, 200, groups.clearMessage(_caller(r)).toJson());
      case ('PUT', ['api', 'me', 'help', final id]) when id.length <= 32:
        final (caller, body) = await _callerAndBody(r);
        final call = HelpCall(
          id: id,
          at: _time(body, 'at') ?? (throw _bad('at is missing.')),
          place: _place(body),
          accuracy: _number(body, 'accuracy'),
        );
        return _send(r, 200, groups.callForHelp(caller, call).toJson());
      case ('DELETE', ['api', 'me', 'help', final id]) when id.length <= 32:
        return _send(r, 200, groups.endHelp(_caller(r), id).toJson());
      case ('POST', ['api', 'leave']):
        groups.leave(_caller(r));
        return _send(r, 200, {});
      case ('POST', ['api', 'lift-times']):
        final (_, body) = await _callerAndBody(r);
        return _addLiftTimes(r, body);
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
    final expiresAt = _time(body, 'expiresAt') ?? (throw _bad('expiresAt is missing.'));
    if (config.createCode.isEmpty && !_creations.allow(_clientOf(r))) throw _tooMany;
    final m = groups.create(
      groupName: _string(body, 'groupName'),
      expiresAt: expiresAt,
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
    if (group == null) return _html(r, 404, invalidInvitePage(_texts(r)));
    final invite = Invite(server: _publicUrl(r), code: group.inviteCode);
    final page = getApp
        ? getAppPage(_texts(r), group: group, invite: invite, appUrl: config.appUrl)
        : invitePage(_texts(r), group: group, invite: invite, follow: !web.isEmpty);
    return _html(r, 200, page);
  }

  Future<void> _followPage(HttpRequest r, String code) {
    _limitGuesses(r);
    final group = _preview(code);
    final page = followPage(
      _texts(r),
      code: group?.inviteCode ?? code.trim().toUpperCase(),
      files: web,
      group: group,
    );
    return _write(r, group == null ? 404 : 200, ContentType.html, page, followHeaders);
  }

  /// In the language of whoever opens the page.
  static Texts _texts(HttpRequest r) => Texts.accepted(r.headers['accept-language']?.join(','));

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
    final address = _clientOf(r);
    final memberId = _caller(r).memberId;
    if (!WebSocketTransformer.isUpgradeRequest(r)) throw _bad('Expected a WebSocket.');
    final open = _sockets.values.expand((s) => s);
    if (open.length >= _maxSockets ||
        open.where((s) => s.address == address).length >= _maxSocketsPerAddress) {
      throw _tooMany;
    }
    final socket = await LiveSocket.upgrade(r, memberId: memberId, address: address);
    final caller = _knownCaller(r);
    if (caller == null) return socket.end(_ended);

    final all = _sockets.putIfAbsent(caller.groupId, () => {});
    void remove() {
      all.remove(socket);
      if (all.isEmpty && identical(_sockets[caller.groupId], all)) _sockets.remove(caller.groupId);
    }

    socket.listen(onDone: remove);
    final own = all.where((s) => s.memberId == memberId).toList();
    if (own.length >= _maxSocketsPerMember) {
      all.remove(own.first);
      own.first.end();
    }
    all.add(socket);
    socket.send(_groupMessage(groups.state(caller)));
  }

  static final _ended = jsonEncode({'type': 'ended'});

  static String _groupMessage(GroupState g) => jsonEncode({'type': 'group', 'group': g.toJson()});

  /// Bundles changes, so ten moving friends cause one message a second, not ten.
  void _broadcastSoon(String groupId) {
    if (!_sockets.containsKey(groupId) || _broadcasts.containsKey(groupId)) return;
    _broadcasts[groupId] = Timer(const Duration(seconds: 1), () {
      _broadcasts.remove(groupId);
      for (final (people, state) in groups.statesOf(groupId)) {
        final message = _groupMessage(state);
        for (final s in _sockets[groupId] ?? const <LiveSocket>{}) {
          if (people.contains(s.memberId)) s.send(message);
        }
      }
    });
  }

  void _endSockets(String groupId) {
    _broadcasts.remove(groupId)?.cancel();
    for (final s in _sockets.remove(groupId) ?? const <LiveSocket>{}) {
      s.end(_ended);
    }
  }

  void _endSocketsOf(String groupId, String memberId) {
    final all = _sockets[groupId];
    if (all == null) return;
    for (final s in all.where((s) => s.memberId == memberId).toList()) {
      all.remove(s);
      s.end(_ended);
    }
  }

  // -------------------------------------------------------------- helpers

  Caller? _knownCaller(HttpRequest r) {
    final header = r.headers.value('authorization') ?? '';
    return header.startsWith('Bearer ') ? groups.authenticate(header.substring(7)) : null;
  }

  Caller _caller(HttpRequest r) =>
      _knownCaller(r) ??
      (throw const ApiError(401, 'unauthorized', 'You are not in this group any more.'));

  /// Asks who it is again after the body, which may arrive slowly: until then the person can
  /// have been removed from the group.
  Future<(Caller, _Json)> _callerAndBody(HttpRequest r) async {
    _caller(r);
    final body = await _body(r);
    return (_caller(r), body);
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
      return clientKey(forwarded.split(',').last.trim());
    }
    return clientKey(peer?.address ?? '');
  }

  static ApiError _bad(String message) => ApiError(400, 'bad_request', message);

  Future<_Json> _body(HttpRequest r) async {
    const tooLarge = ApiError(413, 'too_large', 'The request is too large.');
    if (r.contentLength > _maxBody) throw tooLarge;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in r) {
      bytes.add(chunk);
      if (bytes.length > _maxBody) throw tooLarge;
    }
    try {
      // 1e999 is valid JSON, but becomes Infinity, which can't be sent on as JSON.
      final body = jsonDecode(
        utf8.decode(bytes.takeBytes()),
        reviver: (_, v) => v is double && !v.isFinite ? throw const FormatException() : v,
      );
      return (body as Map).cast<String, Object?>();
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

  static GeoPoint? _place(_Json body) {
    if (body['lat'] == null) return null;
    final (lat, lon) = _latLon(body);
    return GeoPoint(lat, lon, _number(body, 'ele'));
  }

  static double? _number(_Json body, String key) => switch (body[key]) {
    null => null,
    final num v => v.toDouble(),
    _ => throw _bad('$key must be a number.'),
  };

  static DateTime? _time(_Json body, String key) {
    final v = body[key];
    if (v == null) return null;
    // Later ones are no DateTime.
    if (v is! int || v.abs() > 8640000000000000) throw _bad('$key is not a valid time.');
    return DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);
  }

  /// The ids of those a route is for, null for everybody.
  static Set<String>? _people(_Json body) {
    final people = body['for'];
    if (people == null) return null;
    if (people is! List || people.isEmpty || people.any((id) => id is! String)) {
      throw _bad('for must be a list of member ids.');
    }
    return people.cast<String>().toSet();
  }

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
    } on ArgumentError {
      throw _bad('The position has no valid time.');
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
      response.headers.set('server-time', '${DateTime.now().millisecondsSinceEpoch}');
      headers.forEach(response.headers.set);
      response.write(text);
      await response.close();
    } on Object {
      // The phone went away before the answer was sent; nothing to do.
    }
  }
}
