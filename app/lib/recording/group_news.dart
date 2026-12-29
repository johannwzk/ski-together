import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/settings_store.dart';
import '../group/group_api.dart';
import '../group/membership.dart';
import '../ui/strings.dart';
import '../ui/together/meet_title.dart';
import 'recorder.dart';

/// What a phone in a pocket has to say about the group's meeting point.
class MeetNotice {
  const MeetNotice(this.title, this.text, {this.loud = true});

  final String title;
  final String text;
  final bool loud;
}

enum MemberNoticeKind { message, help, helpOver }

/// What somebody in the group has to say.
class MemberNotice {
  const MemberNotice(this.kind, this.title, this.text, {required this.at});

  final MemberNoticeKind kind;
  final String title;
  final String text;

  /// When it was said, which may be long ago after a time without reception.
  final DateTime at;
}

/// Looks now and then what is new in the group while no screen is open: the meeting
/// point, messages and calls for help.
///
/// It compares the group as the server has it with the group as this phone last
/// saw it, on a screen or here. So nothing is told twice, and nothing gets lost
/// in a place without reception.
class GroupNews {
  GroupNews({
    required this.db,
    required this.recorder,
    required this.client,
    required this.watched,
    required this.show,
    required this.showMember,
    this.now = _utcNow,
  });

  final AppDb db;
  final Recorder recorder;
  final http.Client client;

  /// Whether somebody is looking at the app, which then tells the news itself.
  final bool Function() watched;

  /// Shows a notice in place of the one before, or with null takes it away.
  final void Function(MeetNotice?) show;

  /// The same for one member. A call for help has a notice besides the one for messages.
  final void Function(String memberId, MemberNoticeKind kind, MemberNotice?) showMember;
  final DateTime Function() now;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// Right after a position was sent the radio is awake, so asking costs least.
  static const _withPositionSeconds = 30;

  /// While no positions are sent. Longer than the minute between two positions
  /// of somebody standing still, so that those are used as well.
  static const _aloneSeconds = 65;
  static const _offlineSeconds = 30;

  int _tick = 0;
  int _nextWithPosition = 0;
  int _nextAlone = 0;
  bool _asking = false;

  /// What the server's number was when the group was asked for last.
  int? _knownNews;
  String? _rejectedToken;

  /// The meeting point the notice on the phone is about.
  MeetPoint? _shown;

  /// The messages and calls for help with a notice on the phone, by member.
  final _shownMessages = <String, String>{};
  final _shownHelp = <String, String>{};

  /// To be called once a second.
  void tick() {
    _tick++;
    if (_tick >= _nextAlone) unawaited(_ask());
  }

  /// A server that says whether there is [news] is asked only then, and at once.
  void onPositionSent([int? news]) {
    if (news == null) {
      if (_tick >= _nextWithPosition) unawaited(_ask());
    } else if (news != _knownNews) {
      unawaited(_ask(news));
    } else {
      _nextAlone = _tick + _aloneSeconds;
    }
  }

  /// The group was left, or a screen heard of a change.
  void reload() {
    final group = StoredMembership.read(db)?.group;
    if (_shown case final shown? when !_same(shown, group?.meet)) _show(null);
    _clearOld(group);
  }

  void _clearOld(GroupState? group) {
    final members = {for (final m in group?.members ?? const <Member>[]) m.id: m};
    _clearGone(_shownMessages, MemberNoticeKind.message, (id) => members[id]?.message?.id);
    _clearGone(_shownHelp, MemberNoticeKind.help, (id) => members[id]?.help?.id);
  }

  void _clearGone(
    Map<String, String> shown,
    MemberNoticeKind kind,
    String? Function(String memberId) current,
  ) => shown.removeWhere((memberId, id) {
    final gone = current(memberId) != id;
    if (gone) showMember(memberId, kind, null);
    return gone;
  });

  void _show(MeetNotice? notice, [MeetPoint? about]) {
    _shown = about;
    show(notice);
  }

  Future<void> _ask([int? news]) async {
    if (_asking || watched()) return;
    reload();
    final m = StoredMembership.read(db);
    if (m == null || m.token == _rejectedToken) {
      _nextAlone = _tick + _aloneSeconds;
      return;
    }
    _asking = true;
    final asked = now();
    try {
      final group = await GroupApi(m.server, client: client, token: m.token).group();
      _nextWithPosition = _tick + _withPositionSeconds;
      _nextAlone = _tick + _aloneSeconds;
      _knownNews = news;
      await _compare(m, group, asked);
    } catch (e) {
      if (e is GroupException && e.code == 'unauthorized') _rejectedToken = m.token;
      _nextWithPosition = 0;
      _nextAlone = _tick + _offlineSeconds;
    } finally {
      _asking = false;
    }
  }

  Future<void> _compare(StoredMembership m, GroupState group, DateTime asked) async {
    final names = {for (final x in group.members) x.id: x};
    final away = names[m.memberId]?.away ?? false;
    // Who sits out hears of the meeting point once they are back.
    final meet = away ? m.group.meet : group.meet;
    final byMe = meet?.byMemberId == m.memberId;
    final way = meet == null || byMe || _same(meet, m.group.meet) ? null : await _wayTo(meet.geo);
    final said = await _said(m, group, away: away);
    if (watched()) return;
    final before = StoredMembership.setGroup(
      db,
      m.token,
      group.withMeet(meet),
      asked: asked,
      now: now(),
    );
    if (before == null) return;
    _clearOld(group);
    for (final (memberId, id, notice) in said) {
      switch (notice.kind) {
        case MemberNoticeKind.message:
          _shownMessages[memberId] = id;
        case MemberNoticeKind.help:
          _shownHelp[memberId] = id;
        case MemberNoticeKind.helpOver:
      }
      showMember(memberId, notice.kind, notice);
    }
    if (_same(before.group.meet, meet)) return;
    final old = before.group.meet;
    if (meet == null) {
      _show(MeetNotice(S.noticeMeetCancelled, _name(old!) ?? '', loud: false));
    } else if (byMe) {
      _show(null);
    } else {
      _show(meetNotice(meet, names[meet.byMemberId]?.name, moved: old != null, way: way), meet);
    }
  }

  /// What the others said since the group was seen last, with the id of each.
  Future<List<(String, String, MemberNotice)>> _said(
    StoredMembership m,
    GroupState group, {
    required bool away,
  }) async {
    final seen = {for (final x in m.group.members) x.id: x};
    final said = <(String, String, MemberNotice)>[];
    for (final x in group.members) {
      if (x.id == m.memberId) continue;
      final before = seen[x.id];
      final help = x.help;
      if (help != null && help.id != before?.help?.id) {
        final way = help.place == null ? null : await _wayTo(help.place!);
        said.add((x.id, help.id, helpNotice(x.name, help, way: way)));
      } else if (help == null && before?.help != null) {
        said.add((
          x.id,
          before!.help!.id,
          MemberNotice(MemberNoticeKind.helpOver, S.noticeHelpOver(x.name), '', at: now()),
        ));
      }
      final message = x.message;
      if (message == null || message.id == before?.message?.id) continue;
      if (away || message.isOver(now())) continue;
      final way = message.place == null ? null : await _wayTo(message.place!);
      said.add((x.id, message.id, messageNotice(x.name, message, way: way)));
    }
    return said;
  }

  /// Null when it is not known, which must not keep the news from being told.
  Future<Duration?> _wayTo(GeoPoint place) async {
    final at = recorder.last;
    final map = recorder.map;
    if (at == null || map.isEmpty || now().difference(at.time).abs() > _oldPosition) return null;
    final activity = recorder.activity;
    try {
      final seconds = await compute(_secondsTo, (
        map: map,
        rides: {for (final l in map.lifts) l.id: recorder.rideSeconds(l)},
        from: at.geo,
        skier: SkierProfile(
          maxDifficulty: readSettings(db).maxDifficulty,
          speedFactor: learnPace(db.recentRunPaces()),
        ),
        onLiftId: activity.kind == ActivityKind.lift ? activity.featureId : null,
        to: place,
      )).timeout(const Duration(seconds: 10));
      return seconds == null ? null : Duration(seconds: seconds.round());
    } catch (_) {
      return null;
    }
  }

  static const _oldPosition = Duration(minutes: 10);
}

/// The same place under the same name; setting it once more is no news.
bool _same(MeetPoint? a, MeetPoint? b) => a?.geo == b?.geo && a?.label == b?.label;

typedef _Way = ({
  SkiMap map,
  Map<String, int> rides,
  GeoPoint from,
  SkierProfile skier,
  String? onLiftId,
  GeoPoint to,
});

double? _secondsTo(_Way w) => SkiRouter(
  w.map,
  rideSeconds: (l) => w.rides[l.id]!,
).reachFrom(w.from, w.skier, onLiftId: w.onLiftId).secondsTo(w.to);

MeetNotice meetNotice(MeetPoint meet, String? by, {bool moved = false, Duration? way}) =>
    MeetNotice(S.noticeMeet(by, _name(meet), moved: moved), _time(way) ?? S.noticeMeetTap);

MemberNotice messageNotice(String by, GroupMessage message, {Duration? way}) => MemberNotice(
  MemberNoticeKind.message,
  S.noticeMessage(by, message.kind),
  _time(way) ?? S.noticeMemberTap,
  at: message.at,
);

MemberNotice helpNotice(String by, HelpCall help, {Duration? way}) => MemberNotice(
  MemberNoticeKind.help,
  S.noticeHelp(by),
  help.place == null ? S.noticeHelpNoPlace : _time(way) ?? S.noticeMemberTap,
  at: help.at,
);

/// Null when the way is not known, or there already.
String? _time(Duration? way) => switch (((way?.inSeconds ?? 0) / 60).ceil()) {
  0 => null,
  final minutes when minutes < 60 => S.noticeMeetTime('$minutes min'),
  final minutes => S.noticeMeetTime('${minutes ~/ 60} h ${minutes % 60} min'),
};

/// Null for places without a name of their own.
String? _name(MeetPoint meet) => switch (meet.label.trim()) {
  final label when label.isEmpty || label == sentTexts.meetPoint => null,
  final label => meetTitle(label),
};
