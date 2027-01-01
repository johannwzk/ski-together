import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'group_api.dart';
import 'group_notices.dart';
import 'help_outbox.dart';
import 'membership.dart';

/// The screens' side of the group: membership, and the live state over a
/// WebSocket while the app is in the foreground. The own position is sent by the
/// recorder, see `PositionSharer`.
class GroupClient implements GroupController {
  GroupClient({
    required this.db,
    required this.settings,
    required this.client,
    this.onChanged,
    this.notices,
    this.now = _utcNow,
  }) {
    _membership = StoredMembership.read(db);
    _readHelp();
    _show(GroupLink.offline);
    settings.addListener(_onSettings);
  }

  final AppDb db;
  final ValueListenable<AppSettings> settings;
  final http.Client client;

  /// Called when the recorder has to look at the membership again.
  final void Function()? onChanged;

  /// Where the news of the group are told while the app is open.
  final GroupNotices? notices;
  final DateTime Function() now;

  static DateTime _utcNow() => DateTime.now().toUtc();
  static const _pendingLeavesKey = 'pendingLeaves';

  final _view = ValueNotifier(const GroupView());
  late final _help = HelpOutbox(db: db, client: client, now: now);
  final _myHelp = ValueNotifier<MyHelp?>(null);
  Timer? _helpTimer;
  StoredMembership? _membership;
  WebSocket? _socket;
  Timer? _retry;
  int _failures = 0;
  bool _foreground = false;

  /// Counts connection attempts, so that a late answer of an old one is ignored.
  int _attempt = 0;
  bool _profileChecked = false;
  bool _ending = false;
  bool _clearingMeet = false;
  String? _lostGroup;
  bool _lostGroupOver = false;

  @override
  ValueListenable<GroupView> get view => _view;

  @override
  final ValueNotifier<Invite?> pendingInvite = ValueNotifier(null);

  @override
  Invite? get invite {
    final m = _membership;
    return m == null ? null : Invite(server: m.server, code: m.group.inviteCode);
  }

  @override
  final ValueNotifier<bool> showMeet = ValueNotifier(false);

  @override
  final ValueNotifier<bool> showHelp = ValueNotifier(false);

  @override
  final ValueNotifier<String?> showMember = ValueNotifier(null);

  @override
  final ValueNotifier<bool> watched = ValueNotifier(false);

  /// Handles a link that opened the app.
  void openLink(Uri link) {
    // Android hands over a tapped notice before the app is in front again. What
    // the notice is about only the recorder has heard so far.
    if (!_foreground) {
      _membership = StoredMembership.read(db);
      _show(GroupLink.offline);
    }
    if (link.scheme == 'skitogether' && link.host == 'meet') {
      showMeet.value = true;
      return;
    }
    if (link.scheme == 'skitogether' && link.host == 'help') {
      showHelp.value = true;
      return;
    }
    if (link.scheme == 'skitogether' && link.host == 'member') {
      showMember.value = link.pathSegments.firstOrNull;
      return;
    }
    final opened = Invite.parse(link.toString());
    if (opened != null) pendingInvite.value = opened;
  }

  GroupApi _api(Uri server, [String? token]) => GroupApi(server, client: client, token: token);

  // -------------------------------------------------------------- connection

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) {
      _failures = 0;
      // The recorder may have heard of the group in the meantime.
      _membership = StoredMembership.read(db);
      unawaited(_connect());
      unawaited(_sendPendingLeaves());
      unawaited(_deliverHelp());
    } else {
      _disconnect();
    }
  }

  void _disconnect() {
    _attempt++;
    _retry?.cancel();
    unawaited(_socket?.close());
    _socket = null;
    if (_membership != null) _show(GroupLink.offline);
  }

  Future<void> _connect() async {
    _disconnect();
    final m = _membership;
    if (m == null || !_foreground) return;
    final attempt = _attempt;
    _profileChecked = false;
    // Trying again stays "offline", or the notice about it would come and go.
    if (_failures == 0) _show(GroupLink.connecting);
    try {
      final api = _api(m.server, m.token);
      // Also tells apart "no reception" and "no longer a member", which a
      // refused WebSocket does not.
      final state = await api.group();
      if (attempt != _attempt) return;
      _onNews(state, _view.value.link);
      checkAddress(m.server);
      final http = api.url('/api/ws');
      final socket = await WebSocket.connect(
        http.replace(scheme: http.scheme == 'https' ? 'wss' : 'ws').toString(),
        headers: api.authHeaders,
      ).timeout(answerLimit);
      if (attempt != _attempt) {
        unawaited(socket.close());
        return;
      }
      socket.pingInterval = const Duration(seconds: 20);
      _socket = socket;
      socket.listen(
        (data) {
          if (attempt == _attempt) _onMessage(data);
        },
        onError: (_) {},
        onDone: () {
          if (attempt == _attempt) _lost();
        },
      );
    } on GroupException catch (e) {
      if (attempt != _attempt) return;
      e.code == 'unauthorized' ? _forget(lost: true) : _lost();
    } catch (_) {
      if (attempt == _attempt) _lost();
    }
  }

  void _lost() {
    _socket = null;
    _show(GroupLink.offline);
    // With the wait for an answer this finds the group again within half a minute.
    final seconds = (1 << _failures.clamp(0, 4)).clamp(1, 15);
    _failures++;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: seconds), () => unawaited(_connect()));
  }

  void _onMessage(Object? data) {
    if (data is! String) return;
    final Map<String, Object?> message;
    try {
      message = (jsonDecode(data) as Map).cast();
    } catch (_) {
      return;
    }
    switch (message['type']) {
      case 'group':
        _failures = 0;
        _onNews(GroupState.fromJson((message['group']! as Map).cast()), GroupLink.online);
      case 'ended':
        _forget(lost: !_ending);
    }
  }

  /// The server's answer to something I did. It is only shown: what is stored
  /// counts as told, and answers may come later than news that are younger.
  void _onState(GroupState state, GroupLink link) {
    final m = _membership;
    if (m == null) return;
    _membership = m.copyWith(group: state, updatedAt: now());
    _show(link);
    _reconcile(state);
  }

  void _onNews(GroupState state, GroupLink link) {
    _onState(state, link);
    final m = _membership;
    if (m == null) return;
    final watching = watched.value;
    final away = state.members.any((x) => x.id == m.memberId && x.away);
    final cancelledByMe = _clearingMeet && state.meet == null;
    var heard = state;
    final before = StoredMembership.update(db, m.token, (stored) {
      // Who sits out hears of the meeting point once they are back.
      if (away && !watching && !cancelledByMe) heard = state.withMeet(stored.group.meet);
      return stored.copyWith(group: heard, updatedAt: now());
    })?.group;
    final notices = this.notices;
    if (before != null && notices != null) {
      final others = state.meet?.byMemberId != m.memberId;
      if (others && !sameMeet(before.meet, state.meet)) _clearingMeet = false;
      if (cancelledByMe) notices.clear(GroupNoticeKind.meet);
      changesIn(
        cancelledByMe ? before.withMeet(null) : before,
        heard,
        myId: m.memberId,
        now: now(),
        watching: watching,
      ).forEach((change) => change.show(notices));
    }
    _help.compare(state);
    if (_help.pending) unawaited(_deliverHelp());
  }

  /// Repeats what the server missed because there was no reception.
  void _reconcile(GroupState state) {
    final m = _membership!;
    final me = state.members.where((x) => x.id == m.memberId).firstOrNull;
    if (me == null || _profileChecked) return;
    _profileChecked = true;
    final s = settings.value;
    if (me.paused != m.sharingPaused ||
        me.name != s.name ||
        me.color != s.color ||
        me.maxDifficulty != s.maxDifficulty) {
      unawaited(_updateMe().catchError((_) {}));
    }
  }

  void _show(GroupLink link) {
    final m = _membership;
    _view.value = m == null
        ? GroupView(lostGroup: _lostGroup, lostGroupOver: _lostGroupOver)
        : GroupView(
            link: link,
            group: m.group,
            myId: m.memberId,
            server: m.server,
            updatedAt: m.updatedAt,
          );
  }

  /// Only the server knows that a group is over: somebody may have extended it
  /// since this phone last had reception. So nothing is dropped by the clock.
  ///
  /// [lost] when it was not me who left or ended it. Recording goes on either way.
  void _forget({bool lost = false}) {
    final m = _membership;
    if (m != null && lost) {
      _lostGroup = m.group.name;
      // The clock of the phone may be a little behind the server's.
      _lostGroupOver = now().isAfter(m.group.expiresAt.subtract(const Duration(minutes: 1)));
    }
    if (notices case final notices? when m != null) {
      clearNotices(notices, StoredMembership.read(db)?.group ?? m.group);
    }
    if (m == null || !lost) {
      _help.clear();
    } else if (_help.lose(m.token)) {
      notices?.show(helpLostNotice());
    }
    StoredMembership.clear(db);
    _membership = null;
    _disconnect();
    _readHelp();
    _show(GroupLink.none);
    onChanged?.call();
  }

  // ----------------------------------------------------------------- actions

  @override
  Future<ServerInfo> serverInfo(Uri server) => _api(server).info();

  @override
  Future<InvitePreview> preview(Invite invite) async {
    final j = await _api(invite.server).send('GET', '/api/invites/${_segment(invite.code)}');
    return InvitePreview(
      groupName: j['groupName'] as String? ?? '',
      memberCount: (j['memberCount'] as num? ?? 0).toInt(),
      expiresAt: DateTime.fromMillisecondsSinceEpoch((j['expiresAt']! as num).toInt(), isUtc: true),
    );
  }

  static String _segment(String code) => Uri.encodeComponent(code);

  Map<String, Object?> get _profile {
    final s = settings.value;
    return {'color': s.color, 'maxDifficulty': s.maxDifficulty.name};
  }

  @override
  Future<void> create({
    required Uri server,
    required String groupName,
    required DateTime expiresAt,
    String? createCode,
  }) => _enter(server, '/api/groups', {
    'groupName': groupName,
    'memberName': settings.value.name,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
    'createCode': ?createCode,
  });

  @override
  Future<void> join(Invite invite) =>
      _enter(invite.server, '/api/join', {'code': invite.code, 'memberName': settings.value.name});

  Future<void> _enter(Uri server, String path, Map<String, Object?> body) async {
    final json = await _api(server).send('POST', path, body: {...body, ..._profile});
    final joined = Membership.fromJson(json);
    // One group at a time; the old one is left only once the new one is safe.
    if (_membership != null) await leave();
    _lostGroup = null;
    _help.clear();
    notices?.clear(GroupNoticeKind.helpLost);
    _membership = StoredMembership(
      server: server,
      memberId: joined.memberId,
      token: joined.token,
      group: joined.group,
      updatedAt: now(),
    )..write(db);
    onChanged?.call();
    _readHelp();
    _show(GroupLink.connecting);
    _failures = 0;
    unawaited(_connect());
  }

  @override
  Future<void> leave() async {
    final m = _membership;
    if (m == null) return;
    // Works without reception too: the server hears about it later.
    db.putJson(_pendingLeavesKey, [
      ..._pendingLeaves,
      {'server': m.server.toString(), 'token': m.token},
    ]);
    _forget();
    await _sendPendingLeaves();
  }

  List<Map<String, Object?>> get _pendingLeaves => [
    for (final l in db.getJson(_pendingLeavesKey) as List? ?? const []) (l as Map).cast(),
  ];

  Future<void> _sendPendingLeaves() async {
    for (final l in _pendingLeaves) {
      try {
        await _api(
          Uri.parse(l['server']! as String),
          l['token']! as String,
        ).send('POST', '/api/leave');
      } on GroupException catch (e) {
        if (e.code != 'unauthorized' && e.code != 'not_found') continue;
      }
      db.putJson(_pendingLeavesKey, [
        for (final other in _pendingLeaves)
          if (other['token'] != l['token']) other,
      ]);
    }
  }

  @override
  Future<void> setSharingPaused(bool paused) async {
    final m = _membership;
    if (m == null) return;
    // Stops the recorder first; hiding must not depend on reception.
    _membership = m.copyWith(sharingPaused: paused);
    StoredMembership.update(db, m.token, (stored) => stored.copyWith(sharingPaused: paused));
    onChanged?.call();
    try {
      await _updateMe();
    } on GroupException catch (e) {
      // [_reconcile] repeats it with the next connection.
      if (e.code != 'offline') rethrow;
      _profileChecked = false;
    }
  }

  @override
  Future<void> setAway(bool away) => _change('PATCH', '/api/me', {'away': away});

  void _onSettings() {
    final m = _membership;
    final me = _view.value.me;
    final s = settings.value;
    if (m == null || me == null) return;
    if (me.name == s.name && me.color == s.color && me.maxDifficulty == s.maxDifficulty) return;
    unawaited(_updateMe().catchError((_) => _profileChecked = false));
  }

  Future<void> _updateMe() => _change('PATCH', '/api/me', {
    'name': settings.value.name,
    ..._profile,
    'paused': _membership?.sharingPaused ?? false,
  });

  @override
  Future<void> setMeet(GeoPoint where, String label, {DateTime? at}) => _change(
    'PUT',
    '/api/meet',
    {'lat': where.lat, 'lon': where.lon, 'label': label, 'at': ?at?.millisecondsSinceEpoch},
  );

  @override
  Future<void> clearMeet() async {
    _clearingMeet = true;
    try {
      await _change('DELETE', '/api/meet');
    } catch (_) {
      _clearingMeet = false;
      rethrow;
    }
  }

  @override
  Future<void> sendMessage(MessageKind kind, {GeoPoint? where}) => _change(
    'PUT',
    '/api/me/message',
    {'kind': kind.name, 'lat': ?where?.lat, 'lon': ?where?.lon, 'ele': ?where?.ele},
  );

  @override
  Future<void> clearMessage() => _change('DELETE', '/api/me/message');

  @override
  ValueListenable<MyHelp?> get myHelp => _myHelp;

  @override
  Future<void> callForHelp(GeoPoint? where, {double? accuracy}) {
    // The page puts the place right, and may not know yet that the call is over.
    final mine = _myHelp.value;
    mine == null || mine.ended || mine.lost
        ? _help.call(where, accuracy)
        : _help.correct(where, accuracy);
    return _deliverHelp();
  }

  @override
  Future<void> endHelp() {
    _help.end();
    notices?.clear(GroupNoticeKind.helpLost);
    return _deliverHelp();
  }

  void _readHelp() => _myHelp.value = _help.read();

  static const _helpAgain = Duration(seconds: 5);

  /// Until the server has it. The recorder does the same, so it goes on without
  /// a screen.
  Future<void> _deliverHelp() async {
    _helpTimer?.cancel();
    _readHelp();
    final token = _membership?.token;
    final state = await _help.deliver();
    if (state != null && _membership?.token == token) _onState(state, _view.value.link);
    _readHelp();
    _helpTimer?.cancel();
    if (_help.pending) _helpTimer = Timer(_helpAgain, () => unawaited(_deliverHelp()));
  }

  @override
  Future<void> updateGroup({String? name, DateTime? expiresAt}) => _change('PATCH', '/api/group', {
    'name': ?name,
    'expiresAt': ?expiresAt?.millisecondsSinceEpoch,
  });

  @override
  Future<void> endGroup() async {
    final m = _membership;
    if (m == null) return;
    _ending = true;
    try {
      await _request(m, 'DELETE', '/api/group');
      if (_membership?.token == m.token) _forget();
    } finally {
      _ending = false;
    }
  }

  @override
  Future<void> setAdmin(String memberId, bool admin) =>
      _change('PATCH', '/api/members/${_segment(memberId)}', {'admin': admin});

  @override
  Future<void> setMemberAway(String memberId, bool away) =>
      _change('PATCH', '/api/members/${_segment(memberId)}', {'away': away});

  @override
  Future<void> removeMember(String memberId) =>
      _change('DELETE', '/api/members/${_segment(memberId)}');

  @override
  Future<void> setRoute(
    String name,
    List<RouteStop> stops, {
    DateTime? startAt,
    Set<String>? people,
  }) async {
    // Such a server would give it to everybody.
    if (people != null && !(_view.value.group?.routesForSome ?? false)) {
      throw const GroupException('incompatible');
    }
    await _change('PUT', '/api/route', {
      'name': name,
      'stops': [for (final s in stops) s.toJson()],
      'startAt': ?startAt?.millisecondsSinceEpoch,
      'for': ?people?.toList(),
    });
  }

  @override
  Future<void> clearRoute() => _change('DELETE', '/api/route');

  Future<void> _change(String method, String path, [Map<String, Object?>? body]) async {
    final m = _membership;
    if (m == null) return;
    final json = await _request(m, method, path, body);
    if (_membership?.token == m.token) _onState(GroupState.fromJson(json), _view.value.link);
  }

  Future<Map<String, Object?>> _request(
    StoredMembership m,
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    try {
      return await _api(m.server, m.token).send(method, path, body: body);
    } on GroupException catch (e) {
      if (e.code == 'unauthorized' && _membership?.token == m.token) _forget(lost: true);
      rethrow;
    }
  }

  /// Ride times the group's server has learned; null without a group.
  Future<List<LiftTime>?> liftTimes(List<String> liftIds) async {
    final m = _membership;
    return m == null ? null : _api(m.server, m.token).liftTimes(liftIds);
  }

  void dispose() {
    settings.removeListener(_onSettings);
    _helpTimer?.cancel();
    _disconnect();
  }
}
