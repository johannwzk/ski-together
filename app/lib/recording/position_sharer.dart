import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/settings_store.dart';
import '../group/group_api.dart';
import '../group/membership.dart';
import 'recorder.dart';

/// Sends the newest position to the group while recording, and only the newest:
/// what could not be sent in time is not worth sending any more.
class PositionSharer {
  PositionSharer({
    required this.db,
    required this.recorder,
    required this.client,
    this.battery,
  });

  final AppDb db;
  final Recorder recorder;
  final http.Client client;
  final Future<int?> Function()? battery;

  static const _movingSeconds = 10;
  static const _stillSeconds = 60;
  static const _maxBackoff = 120;

  StoredMembership? _membership;
  String? _rejectedToken;
  int _tick = 0;
  int _nextSend = 0;
  int _nextLiftTimes = 0;
  int _failures = 0;
  bool _sending = false;
  TrackPoint? _lastSent;
  (ActivityKind, String?)? _lastActivity;
  int? _batteryPercent;
  double _pace = 1;

  /// Reads group and settings again after the screens changed them.
  void reload() {
    final m = StoredMembership.read(db);
    if (m?.token != _membership?.token || m?.sharingPaused != _membership?.sharingPaused) {
      _nextSend = 0;
      _failures = 0;
    }
    _membership = m;
    if (m != null) _pace = learnPace(db.recentRunPaces());
  }

  /// To be called once a second.
  void tick() {
    if (_tick % 60 == 0) {
      reload();
      unawaited(_readBattery());
    }
    _tick++;
    final m = _membership;
    if (m == null || m.token == _rejectedToken || _sending) return;
    if (!m.group.expiresAt.isAfter(recorder.now())) return;
    if (_tick >= _nextLiftTimes) {
      _nextLiftTimes = _tick + 300;
      unawaited(_sendLiftTimes(m));
    }
    if (m.sharingPaused || recorder.status != RecorderStatus.recording) return;
    final last = recorder.last;
    if (last == null || identical(last, _lastSent)) return;
    // Continuing yesterday's session: the stored point is not where I am now.
    if (recorder.now().difference(last.time).abs() > const Duration(minutes: 2)) return;

    final activity = recorder.activity;
    final changed = _failures == 0 && (activity.kind, activity.featureId) != _lastActivity;
    if (_tick < _nextSend && !changed) return;
    unawaited(_send(m, last, activity));
  }

  Future<void> _send(StoredMembership m, TrackPoint p, Activity activity) async {
    _sending = true;
    try {
      await _api(m).sendPosition(
        LivePosition(
          lat: p.lat,
          lon: p.lon,
          time: p.time,
          ele: p.ele,
          speed: p.speed,
          accuracy: p.accuracy,
          battery: _batteryPercent,
          activity: activity,
          pace: _pace,
        ),
      );
      _failures = 0;
      _lastSent = p;
      _lastActivity = (activity.kind, activity.featureId);
      final still = activity.kind == ActivityKind.rest || (p.speed ?? 1) < 0.5;
      _nextSend = _tick + (still ? _stillSeconds : _movingSeconds);
    } on GroupException catch (e) {
      if (e.code == 'unauthorized') _rejectedToken = m.token;
      final wait = _movingSeconds << _failures.clamp(0, 5);
      _failures++;
      _nextSend = _tick + (wait > _maxBackoff ? _maxBackoff : wait);
    } finally {
      _sending = false;
    }
  }

  Future<void> _sendLiftTimes(StoredMembership m) async {
    if (!readSettings(db).shareLiftTimes) return;
    try {
      // Not older than a day, so that joining a group does not upload the past.
      final rides = db.unsentLiftRides(recorder.now().subtract(const Duration(days: 1)));
      if (rides.isEmpty) return;
      await _api(m).sendLiftRides([
        for (final r in rides) (liftId: r.liftId, seconds: r.seconds),
      ]);
      db.markLiftRidesSent(rides);
    } catch (_) {
      // They stay marked as unsent and go with the next round.
    }
  }

  Future<void> _readBattery() async {
    try {
      _batteryPercent = await battery?.call();
    } catch (_) {
      _batteryPercent = null;
    }
  }

  GroupApi _api(StoredMembership m) => GroupApi(m.server, client: client, token: m.token);
}
