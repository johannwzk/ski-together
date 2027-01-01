import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ski_core/ski_core.dart';

import 'rate_limit.dart';

/// A refused request, turned into the matching HTTP answer.
class ApiError implements Exception {
  const ApiError(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;
}

class _Member {
  _Member({
    required this.id,
    required this.tokenHash,
    required this.name,
    required this.color,
    required this.maxDifficulty,
    this.paused = false,
    this.admin = false,
    this.follower = false,
    this.awaySince,
    this.lastSeen,
  });

  final String id;
  final String tokenHash;
  String name;
  int color;
  Difficulty maxDifficulty;
  bool paused;
  bool admin;
  final bool follower;
  DateTime? awaySince;
  DateTime? lastSeen;

  /// In memory only, never saved.
  LivePosition? position;

  /// Saved without the place.
  GroupMessage? message;

  /// Where they stood last since the [message], or when they sent it.
  GeoPoint? stoodAt;
  HelpCall? help;

  /// A call for help may arrive once more after it was taken back.
  String? lastHelpOver;

  Member get view => Member(
    id: id,
    name: name,
    color: color,
    paused: paused,
    maxDifficulty: maxDifficulty,
    admin: admin,
    follower: follower,
    awaySince: awaySince,
    message: message,
    help: help,
    position: position,
    lastSeen: lastSeen,
  );
}

class _Group {
  _Group({required this.id, required this.name, required this.code, required this.expiresAt});

  final String id;
  String name;
  String code;
  DateTime expiresAt;
  final Map<String, _Member> members = {};
  MeetPoint? meet;

  /// The oldest first. Each member's route is the newest one that is for them.
  final List<SharedRoute> routes = [];

  /// Another number after anything a phone in a pocket has to know of.
  int news = 0;

  /// Whoever has been here longest takes over when the last admin is gone.
  void ensureAdmin() {
    if (members.isEmpty || members.values.any((m) => m.admin)) return;
    final next = members.values.where((m) => !m.follower).firstOrNull ?? members.values.first;
    next.admin = true;
  }

  SharedRoute? routeOf(String memberId) => routes.where((r) => r.isFor(memberId)).lastOrNull;

  /// After a change of the members or routes. What nobody follows any more does not come back later.
  void tidyRoutes() => routes.retainWhere({for (final id in members.keys) routeOf(id)}.contains);

  /// The group without a route: that depends on who asks, see [viewFor].
  GroupState get view => GroupState(
    id: id,
    name: name,
    inviteCode: code,
    expiresAt: expiresAt,
    members: [for (final m in members.values) m.view],
    meet: meet,
    canMessage: true,
    routesForSome: true,
  );

  GroupState viewFor(String memberId) => _viewWith(routeOf(memberId));

  /// A route comes with the members who have it, unless all of them do.
  GroupState _viewWith(SharedRoute? route) {
    if (route == null) return view;
    final people = {
      for (final id in members.keys)
        if (routeOf(id) == route) id,
    };
    return view.withRoute(route.sharedWith(people.length == members.length ? null : people));
  }

  /// What each member gets to see, once for all who see the same.
  List<(Set<String>, GroupState)> get views {
    final byRoute = <SharedRoute?, Set<String>>{};
    for (final id in members.keys) {
      byRoute.putIfAbsent(routeOf(id), () => {}).add(id);
    }
    return [for (final MapEntry(:key, :value) in byRoute.entries) (value, _viewWith(key))];
  }
}

/// Who a request comes from.
class Caller {
  const Caller._(this._group, this._member);
  final _Group _group;
  final _Member _member;
  GroupState get _view => _group.viewFor(memberId);
  String get groupId => _group.id;
  String get memberId => _member.id;
}

/// All groups. Knows nothing about HTTP; [onChanged] and [onEnded] tell the
/// WebSocket side, [onSave] the storage.
class GroupRegistry {
  GroupRegistry({
    required this.maxGroups,
    required this.maxMembers,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? (() => DateTime.now().toUtc()),
       _random = random ?? Random.secure();

  static const maxLifetime = Duration(days: 14);
  static const positionLifetime = Duration(hours: 6);

  /// A closed page cannot say so, and its reader was told that sharing ends with it.
  /// `Texts.shareNote` names this time.
  static const followerPositionLifetime = Duration(minutes: 10);

  /// Whoever sat out yesterday takes part again today.
  static const awayLifetime = Duration(hours: 12);

  /// How long a route for some of the group is kept after they set off.
  static const routeLifetime = Duration(hours: 12);

  /// Without 0/O, 1/I/L so a code can be read out loud.
  static const _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  final int maxGroups;
  final int maxMembers;
  final DateTime Function() _now;
  final Random _random;

  void Function(String groupId) onChanged = (_) {};
  void Function(String groupId) onEnded = (_) {};
  void Function(String groupId, String memberId) onRemoved = (_, _) {};
  void Function() onSave = () {};

  final Map<String, _Group> _groups = {};
  final Map<String, _Group> _byCode = {};
  final Map<String, Caller> _byTokenHash = {};

  /// Every message makes the phones of the others ring. Help has an allowance of its own.
  late final _messages = RateLimiter(burst: 4, refill: const Duration(minutes: 2), now: _now);
  late final _helpCalls = RateLimiter(burst: 5, refill: const Duration(minutes: 5), now: _now);

  int get count => _groups.length;

  Membership create({
    required String groupName,
    required DateTime expiresAt,
    required String memberName,
    required int color,
    required Difficulty maxDifficulty,
  }) {
    sweep();
    if (_groups.length >= maxGroups) {
      throw const ApiError(503, 'too_many_requests', 'This server has no room for more groups.');
    }
    _checkExpiry(expiresAt);
    final code = _newCode();
    final group = _Group(id: _secret(12), name: groupName, code: code, expiresAt: expiresAt);
    _groups[group.id] = group;
    _byCode[code] = group;
    return _addMember(group, memberName, color, maxDifficulty, admin: true);
  }

  void _checkExpiry(DateTime expiresAt) {
    final now = _now();
    if (!expiresAt.isAfter(now) || expiresAt.isAfter(now.add(maxLifetime))) {
      throw const ApiError(400, 'bad_request', 'A group may last at most 14 days.');
    }
  }

  Membership join({
    required String code,
    required String memberName,
    required int color,
    required Difficulty maxDifficulty,
    bool follower = false,
  }) {
    final group = _find(code);
    if (group.members.length >= maxMembers) {
      throw const ApiError(409, 'group_full', 'This group is full.');
    }
    return _addMember(group, memberName, color, maxDifficulty, follower: follower);
  }

  GroupState preview(String code) => _find(code).view;

  Caller? authenticate(String token) {
    final caller = _byTokenHash[_hash(token)];
    if (caller == null || !caller._group.expiresAt.isAfter(_now())) return null;
    return caller;
  }

  GroupState state(Caller c) => c._view;

  /// The state of a group for each of its members. Those who see the same share one.
  List<(Set<String>, GroupState)> statesOf(String groupId) => _groups[groupId]?.views ?? const [];

  GroupState updateMe(
    Caller c, {
    String? name,
    int? color,
    bool? paused,
    bool? away,
    Difficulty? maxDifficulty,
  }) {
    final m = c._member;
    m.name = name ?? m.name;
    m.color = color ?? m.color;
    m.maxDifficulty = maxDifficulty ?? m.maxDifficulty;
    m.paused = paused ?? m.paused;
    if (m.paused) m.position = null;
    if (away != null) _setAway(c._group, m, away);
    _changed(c._group);
    return c._view;
  }

  void setPosition(Caller c, LivePosition p) {
    final m = c._member;
    if (m.paused) return;
    final now = _now();
    // A phone clock that runs ahead must not make a position look fresh for hours.
    final time = p.time.isAfter(now) ? now : p.time;
    if (now.difference(time) > _lifetimeFor(m)) return;
    if (m.position != null && time.isBefore(m.position!.time)) return;
    // Through JSON, so that nothing newer versions add is forgotten here.
    final position = m.position = LivePosition.fromJson({
      ...p.toJson(),
      'time': time.millisecondsSinceEpoch,
    });
    m.lastSeen = now;
    if (_skiedOn(m, position)) {
      m.message = m.stoodAt = null;
      _news(c);
    } else {
      onChanged(c._group.id);
    }
  }

  /// Whether somebody who was waiting, for example, has clearly left. They have to have
  /// stood first: who says it on the lift means the place where it ends.
  static bool _skiedOn(_Member m, LivePosition p) {
    if (!(m.message?.staying ?? false)) return false;
    if (!_moves(p)) {
      m.stoodAt = p.geo;
      return false;
    }
    final from = m.stoodAt;
    return from != null && distanceM(from, p.geo) > _clearlyAway + (p.accuracy ?? 0);
  }

  static const _clearlyAway = 150.0;

  /// On a lift or a run, which a wandering GPS is not. Phones without the app, which send
  /// no activity, have to be faster than on foot.
  static bool _moves(LivePosition p) => switch (p.activity?.kind) {
    ActivityKind.lift || ActivityKind.run => true,
    ActivityKind.rest || ActivityKind.unknown => false,
    null => (p.speed ?? 0) > 3,
  };

  static Duration _lifetimeFor(_Member m) =>
      m.follower ? followerPositionLifetime : positionLifetime;

  GroupState setMeet(Caller c, double lat, double lon, String label, DateTime? at) {
    c._group.meet = MeetPoint(
      lat: lat,
      lon: lon,
      label: label,
      byMemberId: c._member.id,
      setAt: _now(),
      at: at,
    );
    return _news(c);
  }

  GroupState clearMeet(Caller c) {
    c._group.meet = null;
    return _news(c);
  }

  GroupState _news(Caller c) {
    c._group.news = _newsNumber(c._group);
    _changed(c._group);
    return c._view;
  }

  /// The time, so that it goes on growing after a restart.
  int _newsNumber(_Group g) => max(g.news + 1, _now().millisecondsSinceEpoch);

  int newsOf(Caller c) => c._group.news;

  // -------------------------------------------------------------- messages

  static const _slowDown = ApiError(429, 'too_many_requests', 'Too many messages, wait a minute.');

  /// The same message again this soon is a second tap, or a phone that got no answer.
  static const _sameMessage = Duration(seconds: 30);

  GroupState sendMessage(Caller c, MessageKind kind, GeoPoint? place) {
    final last = c._member.message;
    if (last?.kind == kind && _now().difference(last!.at) < _sameMessage) return c._view;
    if (!_messages.allow(c.memberId)) throw _slowDown;
    final m = c._member, p = m.position;
    m.message = GroupMessage(id: _secret(6), kind: kind, at: _now(), place: place);
    m.stoodAt = p == null || _moves(p) ? null : p.geo;
    return _news(c);
  }

  GroupState clearMessage(Caller c) {
    c._member
      ..message = null
      ..stoodAt = null;
    return _news(c);
  }

  /// The same [HelpCall.id] once more only changes the place.
  GroupState callForHelp(Caller c, HelpCall call) {
    final m = c._member, now = _now(), known = m.help;
    if (m.lastHelpOver == call.id) return c._view;
    final again = known?.id == call.id;
    if (!again && !_helpCalls.allow(m.id)) throw _slowDown;
    m.help = HelpCall(
      id: call.id,
      at: again
          ? known!.at
          : call.at.isAfter(now) || now.difference(call.at) > HelpCall.lifetime
          ? now
          : call.at,
      place: call.place,
      accuracy: call.accuracy,
    );
    if (!again) return _news(c);
    _changed(c._group);
    return c._view;
  }

  GroupState endHelp(Caller c, String id) {
    final m = c._member;
    m.lastHelpOver = id;
    if (m.help?.id != id) return c._view;
    m.help = null;
    return _news(c);
  }

  void leave(Caller c) => _remove(c._group, c._member);

  void _remove(_Group g, _Member m) {
    g.members.remove(m.id);
    _byTokenHash.remove(m.tokenHash);
    onRemoved(g.id, m.id);
    if (g.members.isEmpty) {
      _end(g);
    } else {
      g.ensureAdmin();
      g.tidyRoutes();
      _changed(g);
    }
  }

  // ---------------------------------------------------------------- admins

  _Group _managed(Caller c) {
    if (!c._member.admin) {
      throw const ApiError(403, 'not_admin', 'Only admins of the group can do this.');
    }
    return c._group;
  }

  _Member _memberOf(_Group g, String id) =>
      g.members[id] ?? (throw const ApiError(404, 'not_found', 'Not in this group any more.'));

  GroupState updateGroup(Caller c, {String? name, DateTime? expiresAt}) {
    final g = _managed(c);
    if (expiresAt != null) _checkExpiry(expiresAt);
    g.name = name ?? g.name;
    g.expiresAt = expiresAt ?? g.expiresAt;
    _changed(g);
    return c._view;
  }

  void endGroup(Caller c) => _end(_managed(c));

  /// Leaves someone out of meeting points and arrival times for a while, or takes them
  /// back in. Everyone can do it for themselves with [updateMe].
  GroupState setAway(Caller c, String memberId, bool away) {
    final g = _managed(c);
    _setAway(g, _memberOf(g, memberId), away);
    _changed(g);
    return c._view;
  }

  /// The phone of somebody who is back looks at what they missed.
  void _setAway(_Group g, _Member m, bool away) {
    m.awaySince = away ? m.awaySince ?? _now() : null;
    g.news = _newsNumber(g);
  }

  GroupState setAdmin(Caller c, String memberId, bool admin) {
    final g = _managed(c);
    final m = _memberOf(g, memberId);
    if (!admin && !g.members.values.any((x) => x.admin && x.id != memberId)) {
      throw const ApiError(400, 'bad_request', 'A group needs at least one admin.');
    }
    m.admin = admin;
    _changed(g);
    return c._view;
  }

  /// Also changes the invite code, or the person could come straight back.
  GroupState removeMember(Caller c, String memberId) {
    final g = _managed(c);
    final m = _memberOf(g, memberId);
    if (m == c._member) throw const ApiError(400, 'bad_request', 'Leave the group instead.');
    _byCode.remove(g.code);
    g.code = _newCode();
    _byCode[g.code] = g;
    _remove(g, m);
    return c._view;
  }

  /// Without [people] the route is for everybody, also for those who join later.
  GroupState setRoute(
    Caller c,
    String name,
    List<RouteStop> stops, {
    DateTime? startAt,
    Set<String>? people,
  }) {
    final g = _managed(c);
    final now = _now();
    if (startAt != null &&
        (startAt.isBefore(now.subtract(const Duration(days: 1))) || startAt.isAfter(g.expiresAt))) {
      throw const ApiError(400, 'bad_request', 'startAt is not within the time of the group.');
    }
    final here = people?.intersection(g.members.keys.toSet());
    if (here != null && here.isEmpty) {
      throw const ApiError(404, 'not_found', 'None of them is in this group any more.');
    }
    g.routes.add(
      SharedRoute(
        name: name,
        stops: stops,
        byMemberId: c._member.id,
        setAt: now,
        startAt: startAt,
        people: here?.length == g.members.length ? null : here,
      ),
    );
    g.tidyRoutes();
    _changed(g);
    return c._view;
  }

  /// Ends the route of the caller, for all who have it.
  GroupState clearRoute(Caller c) {
    final g = _managed(c);
    g.routes.remove(g.routeOf(c.memberId));
    _changed(g);
    return c._view;
  }

  /// Deletes expired groups and old positions.
  void sweep() {
    final now = _now();
    _messages.sweep();
    _helpCalls.sweep();
    for (final g in _groups.values.toList()) {
      if (!g.expiresAt.isAfter(now)) {
        _end(g);
        continue;
      }
      // One for some hides the one for everybody only on its own day.
      final routes = g.routes.length;
      g.routes.removeWhere(
        (r) => r.people != null && now.difference(r.startAt ?? r.setAt) > routeLifetime,
      );
      var changed = g.routes.length != routes, news = false;
      for (final m in g.members.values) {
        final p = m.position;
        if (p != null && now.difference(p.time) > _lifetimeFor(m)) {
          m.position = null;
          changed = true;
        }
        if (m.message case final message? when g.view.isOver(message, now)) {
          m.message = m.stoodAt = null;
          // Or a phone in a pocket would go on showing it.
          changed = news = true;
        }
        if (m.help case final help? when now.difference(help.at) > HelpCall.lifetime) {
          m.help = null;
          changed = true;
        }
        final since = m.awaySince;
        if (since != null && now.difference(since) > awayLifetime) {
          m.awaySince = null;
          changed = true;
        }
      }
      if (news) g.news = _newsNumber(g);
      if (changed) _changed(g);
    }
  }

  /// What is written to disk: everything except where somebody was.
  Map<String, Object?> toJson() => {
    'groups': [
      for (final g in _groups.values)
        {
          'id': g.id,
          'name': g.name,
          'code': g.code,
          'expiresAt': g.expiresAt.millisecondsSinceEpoch,
          'meet': g.meet?.toJson(),
          'routes': [for (final r in g.routes) r.toJson()],
          'members': [
            for (final m in g.members.values)
              {
                ...m.view.toJson()
                  ..remove('position')
                  ..remove('lastSeen'),
                if (m.message case final x?)
                  'message': GroupMessage(id: x.id, kind: x.kind, at: x.at).toJson(),
                if (m.help case final x?) 'help': HelpCall(id: x.id, at: x.at).toJson(),
                'tokenHash': m.tokenHash,
              },
          ],
        },
    ],
  };

  void load(Map<String, Object?> json) {
    for (final raw in json['groups'] as List) {
      final j = (raw as Map).cast<String, Object?>();
      final g = _Group(
        id: j['id'] as String,
        name: j['name'] as String,
        code: j['code'] as String,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(j['expiresAt'] as int, isUtc: true),
      );
      final meet = j['meet'];
      if (meet != null) g.meet = MeetPoint.fromJson((meet as Map).cast<String, Object?>());
      // Up to 0.4.1 there was one route for everybody.
      for (final r in j['routes'] as List? ?? [?j['route']]) {
        g.routes.add(SharedRoute.fromJson((r as Map).cast<String, Object?>()));
      }
      for (final rawMember in j['members'] as List) {
        final mj = (rawMember as Map).cast<String, Object?>();
        final v = Member.fromJson(mj);
        _register(
          g,
          _Member(
              id: v.id,
              tokenHash: mj['tokenHash'] as String,
              name: v.name,
              color: v.color,
              maxDifficulty: v.maxDifficulty,
              paused: v.paused,
              admin: v.admin,
              follower: v.follower,
              awaySince: v.awaySince,
            )
            ..message = v.message
            ..help = v.help,
        );
      }
      g.news = _newsNumber(g);
      g.ensureAdmin();
      _groups[g.id] = g;
      _byCode[g.code] = g;
    }
    sweep();
  }

  _Group _find(String code) {
    final group = _byCode[code.trim().toUpperCase()];
    if (group == null || !group.expiresAt.isAfter(_now())) {
      throw const ApiError(404, 'not_found', 'This invite is not valid any more.');
    }
    return group;
  }

  Membership _addMember(
    _Group g,
    String name,
    int color,
    Difficulty maxDifficulty, {
    bool admin = false,
    bool follower = false,
  }) {
    final token = _secret(32);
    final m = _Member(
      id: _secret(9),
      tokenHash: _hash(token),
      name: name,
      color: color,
      maxDifficulty: maxDifficulty,
      admin: admin,
      follower: follower,
      lastSeen: _now(),
    );
    _register(g, m);
    _changed(g);
    return Membership(memberId: m.id, token: token, group: g.viewFor(m.id));
  }

  void _register(_Group g, _Member m) {
    g.members[m.id] = m;
    _byTokenHash[m.tokenHash] = Caller._(g, m);
  }

  void _end(_Group g) {
    _groups.remove(g.id);
    _byCode.remove(g.code);
    for (final m in g.members.values) {
      _byTokenHash.remove(m.tokenHash);
    }
    onEnded(g.id);
    onSave();
  }

  void _changed(_Group g) {
    onChanged(g.id);
    onSave();
  }

  String _newCode() {
    var code = _code();
    while (_byCode.containsKey(code)) {
      code = _code();
    }
    return code;
  }

  String _code() =>
      [for (var i = 0; i < 8; i++) _codeAlphabet[_random.nextInt(_codeAlphabet.length)]].join();

  String _secret(int bytes) =>
      base64Url.encode([for (var i = 0; i < bytes; i++) _random.nextInt(256)]).replaceAll('=', '');

  // Tokens are 256 random bits, so a plain hash is enough: there is nothing to guess.
  static String _hash(String token) => sha256.convert(utf8.encode(token)).toString();
}
