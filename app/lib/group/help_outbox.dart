import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'group_api.dart';
import 'membership.dart';

/// My own call for help, kept on the phone until the server has it.
///
/// Both the screens and the recorder deliver it, so that it goes out as soon as
/// there is reception, also with the phone back in the pocket. Sending the same
/// thing twice does no harm.
class HelpOutbox {
  HelpOutbox({required this.db, required this.client, this.now = _utcNow});

  final AppDb db;
  final http.Client client;
  final DateTime Function() now;

  static DateTime _utcNow() => DateTime.now().toUtc();
  static const _key = 'help';

  bool _sending = false;

  /// Null also once the call is over, or when it was for another group.
  MyHelp? read() => _read()?.view;

  _Stored? _read() => _stored(db, now());

  static _Stored? _stored(AppDb db, DateTime now) {
    final j = db.getJson(_key) as Map<String, Object?>?;
    if (j == null) return null;
    final stored = _Stored.fromJson(j);
    if (now.difference(stored.call.at) > HelpCall.lifetime) return null;
    return stored.lost || stored.token == StoredMembership.read(db)?.token ? stored : null;
  }

  /// Whether a call is out, or taken back without the group knowing it yet.
  static bool isOut(AppDb db, DateTime now) => _stored(db, now)?.lost == false;

  /// Once more while a call is out corrects its place.
  void call(GeoPoint? place, double? accuracy) => db.transaction(() {
    final token = StoredMembership.read(db)?.token;
    if (token == null) return;
    final open = switch (_read()) {
      final s? when !s.ended && !s.lost => s,
      _ => null,
    };
    _write(
      _Stored(
        token: token,
        change: (open?.change ?? 0) + 1,
        call: HelpCall(
          id: open?.call.id ?? _newId(),
          at: open?.call.at ?? now(),
          place: place ?? open?.call.place,
          accuracy: place == null ? open?.call.accuracy : accuracy,
        ),
        sentAt: open?.sentAt,
      ),
    );
  });

  void end() => db.transaction(() {
    final open = _read();
    if (open == null || open.ended) return;
    _write(open.lost ? null : open.changed(change: open.change + 1, ended: true));
  });

  /// Forgets the call, because I left the group or am in a new one.
  void clear() => _write(null);

  /// To be called when I am no longer in the group with [token], without having
  /// left it. Returns true, once, when a call was out: friends no longer see it.
  bool lose(String token) => db.transaction(() {
    final open = _read();
    if (open == null || open.lost || open.token != token) return false;
    _write(open.ended ? null : open.changed(lost: true));
    return !open.ended;
  });

  static const _sureAfter = Duration(minutes: 1);

  /// Sends the call again when the server does not have it, or only without its
  /// place: it writes no places down, so a restart loses them. [group] is what the
  /// server just said.
  void compare(GroupState group) => db.transaction(() {
    final open = _read(), m = StoredMembership.read(db);
    if (open == null || m == null || open.ended || open.pending || !group.canMessage) return;
    // The answer may have been on its way before the call was.
    final sent = open.sentAt;
    if (sent == null || now().difference(sent) < _sureAfter) return;
    final there = group.members.where((x) => x.id == m.memberId).firstOrNull?.help;
    if (there?.id == open.call.id && (there?.place != null || open.call.place == null)) return;
    _write(open.changed(change: open.change + 1));
  });

  static String _newId() {
    final random = Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(16).toRadixString(16)].join();
  }

  void _write(_Stored? s) => db.putJson(_key, s?.toJson());

  /// Whether the server does not know the newest state yet.
  bool get pending => _read()?.pending ?? false;

  /// Tries once. Returns the group when the server answered.
  Future<GroupState?> deliver() async {
    final m = StoredMembership.read(db);
    final s = _read();
    if (_sending || m == null || s == null || !s.pending) return null;
    _sending = true;
    try {
      final json = await GroupApi(m.server, client: client, token: m.token).send(
        s.ended ? 'DELETE' : 'PUT',
        '/api/me/help/${s.call.id}',
        body: s.ended ? null : (s.call.toJson()..remove('id')),
      );
      db.transaction(() {
        final newest = _read();
        if (newest == null || newest.call.id != s.call.id) return;
        // Changed while it was on its way: that goes out next.
        _write(
          newest.change != s.change
              ? newest.changed(sentAt: now())
              : newest.ended
              ? null
              : newest.changed(sentAt: now(), sentChange: s.change),
        );
      });
      return GroupState.fromJson(json);
    } on GroupException {
      return null;
    } finally {
      _sending = false;
    }
  }
}

class _Stored {
  const _Stored({
    required this.token,
    required this.call,
    required this.change,
    this.sentChange = 0,
    this.sentAt,
    this.ended = false,
    this.lost = false,
  });

  final String token;
  final HelpCall call;

  /// Counts what I did, to tell whether the server has the newest of it.
  final int change;
  final int sentChange;
  final DateTime? sentAt;
  final bool ended;
  final bool lost;

  bool get pending => change != sentChange && !lost;

  MyHelp get view =>
      MyHelp(at: call.at, place: call.place, sentAt: sentAt, ended: ended, lost: lost);

  _Stored changed({int? change, int? sentChange, DateTime? sentAt, bool? ended, bool? lost}) =>
      _Stored(
        token: token,
        call: call,
        change: change ?? this.change,
        sentChange: sentChange ?? this.sentChange,
        sentAt: sentAt ?? this.sentAt,
        ended: ended ?? this.ended,
        lost: lost ?? this.lost,
      );

  Map<String, Object?> toJson() => {
    'token': token,
    'call': call.toJson(),
    'change': change,
    'sentChange': sentChange,
    'sentAt': sentAt?.millisecondsSinceEpoch,
    'ended': ended,
    'lost': lost,
  };

  static _Stored fromJson(Map<String, Object?> j) => _Stored(
    token: j['token']! as String,
    call: HelpCall.fromJson((j['call']! as Map).cast()),
    change: j['change']! as int,
    sentChange: j['sentChange']! as int,
    sentAt: switch (j['sentAt']) {
      final int t => DateTime.fromMillisecondsSinceEpoch(t, isUtc: true),
      _ => null,
    },
    ended: j['ended']! as bool,
    lost: j['lost'] as bool? ?? false,
  );
}
