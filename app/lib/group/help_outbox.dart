import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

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

  /// What the full phone could not store, with what it has stored instead. Once that
  /// is changed by somebody else, this is out of date.
  ({String stored, _Stored? mine})? _unsaved;

  /// Null also once the call is over, or when it was for another group.
  MyHelp? read() => _read()?.view;

  _Stored? _read() {
    if (_unsaved case final u? when u.stored == _json) return _good(u.mine, db, now());
    _unsaved = null;
    return _stored(db, now());
  }

  String get _json => jsonEncode(db.getJson(_key));

  static _Stored? _stored(AppDb db, DateTime now) {
    final j = db.getJson(_key) as Map<String, Object?>?;
    return _good(j == null ? null : _Stored.fromJson(j), db, now);
  }

  static _Stored? _good(_Stored? s, AppDb db, DateTime now) {
    if (s == null || now.difference(s.call.at) > HelpCall.lifetime) return null;
    return s.lost || s.token == StoredMembership.read(db)?.token ? s : null;
  }

  /// In one go, as the screens and the recorder both change it.
  void _change(_Stored? Function(_Stored? s) edit) {
    try {
      db.transaction(() {
        final before = _read(), after = edit(before);
        if (after == null || _unsaved != null || !identical(after, before)) {
          db.putJson(_key, after?.toJson());
        }
      });
      _unsaved = null;
    } on SqliteException {
      // A phone without room for it still has to call for help.
      _unsaved = (stored: _json, mine: edit(_read()));
    }
  }

  /// Whether a call is out, or taken back without the group knowing it yet.
  static bool isOut(AppDb db, DateTime now) => _stored(db, now)?.lost == false;

  /// Once more while a call is out corrects its place.
  void call(GeoPoint? place, double? accuracy) => _change((s) {
    if (s != null && s.open) return s.moved(place, accuracy);
    final token = StoredMembership.read(db)?.token;
    if (token == null) return s;
    final call = HelpCall(id: _newId(), at: now(), place: place, accuracy: accuracy);
    return _Stored(token: token, change: 1, call: call);
  });

  /// Changes the place of a call that is still out. Never makes a new one: it may have
  /// ended a moment ago.
  void correct(GeoPoint? place, double? accuracy) =>
      _change((s) => s != null && s.open ? s.moved(place, accuracy) : s);

  void end() => _change(
    (s) => s == null || s.lost
        ? null
        : s.ended
        ? s
        : s.changed(change: s.change + 1, ended: true),
  );

  /// Forgets the call, because I left the group or am in a new one.
  void clear() => _change((_) => null);

  /// To be called when I am no longer in the group with [token], without having
  /// left it. Returns true, once, when a call was out: friends no longer see it.
  bool lose(String token) {
    var wasOut = false;
    _change((s) {
      if (s == null || s.lost || s.token != token) return s;
      wasOut = !s.ended;
      return s.ended ? null : s.changed(lost: true);
    });
    return wasOut;
  }

  static const _sureAfter = Duration(minutes: 1);

  /// Sends the call again when the server does not have it, or only without its
  /// place: it writes no places down, so a restart loses them. [group] is what the
  /// server just said.
  void compare(GroupState group) => _change((s) {
    final m = StoredMembership.read(db);
    if (s == null || m == null || !s.open || s.pending || !group.canMessage) return s;
    // The answer may have been on its way before the call was.
    final sent = s.sentAt;
    if (sent == null || now().difference(sent) < _sureAfter) return s;
    final there = group.members.where((x) => x.id == m.memberId).firstOrNull?.help;
    if (there?.id == s.call.id && (there?.place != null || s.call.place == null)) return s;
    return s.changed(change: s.change + 1);
  });

  static String _newId() {
    final random = Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(16).toRadixString(16)].join();
  }

  /// Whether the server or the storage does not have the newest state yet.
  bool get pending => (_read()?.pending ?? false) || _unsaved != null;

  /// Tries once. Returns the group when the server answered.
  Future<GroupState?> deliver() async {
    if (_unsaved != null) _change((s) => s);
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
      _change((newest) {
        if (newest == null || newest.call.id != s.call.id) return newest;
        // Changed while it was on its way: that goes out next.
        return newest.change != s.change
            ? newest.changed(sentAt: now())
            : newest.ended
            ? null
            : newest.changed(sentAt: now(), sentChange: s.change);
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

  bool get open => !ended && !lost;
  bool get pending => change != sentChange && !lost;

  MyHelp get view =>
      MyHelp(at: call.at, place: call.place, sentAt: sentAt, ended: ended, lost: lost);

  /// Without a [place] the last one stays.
  _Stored moved(GeoPoint? place, double? accuracy) => changed(
    change: change + 1,
    call: place == null
        ? null
        : HelpCall(id: call.id, at: call.at, place: place, accuracy: accuracy),
  );

  _Stored changed({
    HelpCall? call,
    int? change,
    int? sentChange,
    DateTime? sentAt,
    bool? ended,
    bool? lost,
  }) => _Stored(
    token: token,
    call: call ?? this.call,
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
