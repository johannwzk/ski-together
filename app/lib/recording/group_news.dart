import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/settings_store.dart';
import '../group/group_api.dart';
import '../group/membership.dart';
import 'recorder.dart';

/// What a phone in a pocket has to say about the group's meeting point.
class MeetNotice {
  const MeetNotice(this.title, this.text, {this.loud = true});

  final String title;
  final String text;
  final bool loud;
}

/// Looks now and then whether the meeting point changed while no screen is open.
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
    this.now = _utcNow,
  });

  final AppDb db;
  final Recorder recorder;
  final http.Client client;

  /// Whether somebody is looking at the app, which then tells the news itself.
  final bool Function() watched;

  /// Shows a notice in place of the one before, or with null takes it away.
  final void Function(MeetNotice?) show;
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

  /// The group was left, or the meeting point changed on a screen.
  void reload() {
    if (_shown case final shown? when !_same(shown, StoredMembership.read(db)?.group.meet)) {
      _show(null);
    }
  }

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
    if (names[m.memberId]?.away ?? false) return;
    final meet = group.meet;
    final byMe = meet?.byMemberId == m.memberId;
    final way = meet == null || byMe || _same(meet, m.group.meet) ? null : await _wayTo(meet.geo);
    if (watched()) return;
    final before = StoredMembership.setGroup(db, m.token, group, asked: asked, now: now());
    if (before == null || _same(before.group.meet, meet)) return;
    final old = before.group.meet;
    if (meet == null) {
      _show(MeetNotice('Meeting point cancelled', _name(old!) ?? '', loud: false));
    } else if (byMe) {
      _show(null);
    } else {
      _show(meetNotice(meet, names[meet.byMemberId]?.name, moved: old != null, way: way), meet);
    }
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

MeetNotice meetNotice(MeetPoint meet, String? by, {bool moved = false, Duration? way}) {
  final place = _name(meet);
  final minutes = way == null ? 0 : (way.inSeconds / 60).ceil();
  return MeetNotice(
    switch ((by, place)) {
      (null, null) => moved ? 'The meeting point was moved' : 'New meeting point',
      (null, _) => moved ? 'Now meet at $place' : 'Meet at $place',
      (_, null) => moved ? '$by moved the meeting point' : '$by set a meeting point',
      (_, _) => moved ? '$by: now meet at $place' : '$by: meet at $place',
    },
    switch (minutes) {
      0 => 'Tap to see it on the map',
      < 60 => 'About $minutes min for you',
      _ => 'About ${minutes ~/ 60} h ${minutes % 60} min for you',
    },
  );
}

/// Null for places without a name of their own.
String? _name(MeetPoint meet) => switch (meet.label.trim()) {
  '' || 'Meeting point' => null,
  final name => name,
};
