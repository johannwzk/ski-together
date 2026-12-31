import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/settings_store.dart';
import '../group/group_api.dart';
import '../group/group_notices.dart';
import '../group/help_outbox.dart';
import '../group/membership.dart';
import 'recorder.dart';

/// Looks now and then what is new in the group while no screen is open: the meeting
/// point, messages and calls for help.
///
/// It compares the group as the server has it with the group as this phone last
/// saw it, on a screen or here. While a screen is open, that one does the same;
/// see [changesIn].
class GroupNews {
  GroupNews({
    required this.db,
    required this.recorder,
    required this.client,
    required this.help,
    required this.watched,
    required this.notices,
    this.now = _utcNow,
  });

  final AppDb db;
  final Recorder recorder;
  final http.Client client;

  final HelpOutbox help;

  /// Whether the app is open, which then hears and tells the news itself.
  final bool Function() watched;
  final GroupNotices notices;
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

  Future<void> _ask([int? news]) async {
    if (_asking || watched()) return;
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
      if (e is GroupException && e.code == 'unauthorized') {
        _rejectedToken = m.token;
        clearNotices(notices, m.group);
        if (help.lose(m.token)) notices.show(helpLostNotice());
      }
      _nextWithPosition = 0;
      _nextAlone = _tick + _offlineSeconds;
    } finally {
      _asking = false;
    }
  }

  Future<void> _compare(StoredMembership m, GroupState group, DateTime asked) async {
    help.compare(group);
    final away = group.members.any((x) => x.id == m.memberId && x.away);
    // Who sits out hears of the meeting point once they are back.
    final heard = away ? group.withMeet(m.group.meet) : group;
    final changes = changesIn(m.group, heard, myId: m.memberId, now: now());
    final ways = [for (final c in changes) c.place == null ? null : await _wayTo(c.place!)];
    if (watched()) return;
    final before = StoredMembership.setGroup(db, m.token, heard, asked: asked, now: now());
    if (before == null) return;
    for (final (i, change) in changes.indexed) {
      change.show(notices, way: ways[i]);
    }
  }

  /// Null when it is not known, which must not keep the news from being told.
  Future<Duration?> _wayTo(GeoPoint place) async {
    final at = recorder.last;
    final map = recorder.map;
    final age = recorder.lastAge;
    if (at == null || map.isEmpty || age == null || age > _oldPosition.inSeconds) return null;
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
