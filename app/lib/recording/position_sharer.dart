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
    this.batterySaver,
    this.possibleAccident,
    this.onSent,
  });

  final AppDb db;
  final Recorder recorder;
  final http.Client client;
  final Future<int?> Function()? battery;

  /// Whether the battery saver stops the GPS.
  final bool Function()? batterySaver;

  /// See [AccidentWatch].
  final bool Function()? possibleAccident;

  /// With the number of the news from [GroupApi.sendPosition].
  final void Function(int? news)? onSent;

  static const _movingSeconds = 10;
  static const _stillSeconds = 60;
  static const _tooOldSeconds = 120;

  /// Setting off again after a stop: that far or that fast for some seconds.
  /// Slower than that is the queue at a lift.
  static const _setOffM = 30;
  static const _setOffSpeed = 2;
  static const _setOffFixes = 3;

  /// Short, so that friends see somebody soon after a valley without reception.
  static const _maxBackoff = 15;

  /// With little battery left, being found matters more than being followed.
  static const _lowBattery = 15;
  static const _lowBatterySeconds = 60;

  StoredMembership? _membership;
  String? _rejectedToken;
  int _tick = 0;
  int _nextSend = 0;
  int _nextEarly = 0;
  int _nextLiftTimes = 0;
  int _failures = 0;
  bool _sending = false;
  TrackPoint? _lastSent;
  bool _sentSaver = false;
  bool _sentAccident = false;
  TrackPoint? _seen;
  int _fastFixes = 0;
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
    if (_tick >= _nextLiftTimes) {
      _nextLiftTimes = _tick + 300;
      unawaited(_sendLiftTimes(m));
    }
    if (m.sharingPaused || recorder.status != RecorderStatus.recording) return;
    final last = recorder.last;
    if (last == null) return;
    if (!identical(last, _seen)) {
      _seen = last;
      _fastFixes = (last.speed ?? 0) > _setOffSpeed ? _fastFixes + 1 : 0;
    }
    // To be told while it still can be, with the last place there is, however old.
    final saverCameOn = _saverOn && !_sentSaver;
    if (identical(last, _lastSent) && !saverCameOn) return;
    // Continuing yesterday's session: the stored point is not where I am now.
    final age = recorder.lastAge;
    if (age == null || age >= _tooOldSeconds && !saverCameOn) return;

    final activity = recorder.activity;
    final early =
        _failures == 0 &&
        (saverCameOn ||
            _accident && !_sentAccident ||
            !_batteryLow &&
                _tick >= _nextEarly &&
                ((activity.kind, activity.featureId) != _lastActivity || _setOff(last)));
    if (_tick < _nextSend && !early) return;
    unawaited(_send(m, last, activity));
  }

  /// Sends [p] although nothing is recorded, because I have called for help.
  void share(TrackPoint p) {
    final m = _membership;
    if (m == null || m.sharingPaused || m.token == _rejectedToken || _sending) return;
    unawaited(_send(m, p, const Activity(kind: ActivityKind.unknown)));
  }

  bool _setOff(TrackPoint p) {
    if (_fastFixes >= _setOffFixes) return true;
    final from = _lastSent;
    final unsure = p.accuracy ?? 0;
    return from != null && distanceM(from.geo, p.geo) > (unsure > _setOffM ? unsure : _setOffM);
  }

  Future<void> _send(StoredMembership m, TrackPoint p, Activity activity) async {
    _sending = true;
    final saver = _saverOn;
    final accident = _accident;
    try {
      final (:expiresAt, :news) = await _api(m).sendPosition(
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
          batterySaver: saver,
          possibleAccident: accident,
        ),
      );
      _failures = 0;
      _lastSent = p;
      _sentSaver = saver;
      _sentAccident = accident;
      _lastActivity = (activity.kind, activity.featureId);
      final speed = p.speed ?? 1;
      final still = speed < 0.5 || activity.kind == ActivityKind.rest && speed < _setOffSpeed;
      _nextEarly = _tick + _movingSeconds;
      _nextSend =
          _tick +
          (_batteryLow
              ? _lowBatterySeconds
              : still
              ? _stillSeconds
              : _movingSeconds);
      if (expiresAt != null && expiresAt != m.group.expiresAt) _keepExpiry(m, expiresAt);
      onSent?.call(news);
    } on GroupException catch (e) {
      if (e.code == 'unauthorized') _rejectedToken = m.token;
      final wait = _movingSeconds << _failures.clamp(0, 5);
      _failures++;
      _nextSend = _tick + (wait > _maxBackoff ? _maxBackoff : wait);
    } finally {
      _sending = false;
    }
  }

  void _keepExpiry(StoredMembership m, DateTime expiresAt) {
    try {
      StoredMembership.setExpiry(db, m.token, expiresAt);
      reload();
    } catch (_) {
      // The next answer brings it again.
    }
  }

  Future<void> _sendLiftTimes(StoredMembership m) async {
    if (!readSettings(db).shareLiftTimes) return;
    try {
      // Not older than a day, so that joining a group does not upload the past.
      final rides = db.unsentLiftRides(recorder.now().subtract(const Duration(days: 1)));
      if (rides.isEmpty) return;
      await _api(m).sendLiftRides([for (final r in rides) (liftId: r.liftId, seconds: r.seconds)]);
      db.markLiftRidesSent(rides);
    } catch (_) {
      // They stay marked as unsent and go with the next round.
    }
  }

  bool get _saverOn => batterySaver?.call() ?? false;
  bool get _accident => possibleAccident?.call() ?? false;

  /// Whether the group gets my position while recording.
  bool get isSharing {
    final m = _membership;
    return m != null && !m.sharingPaused && m.token != _rejectedToken;
  }

  bool get _batteryLow => (_batteryPercent ?? 100) < _lowBattery;

  Future<void> _readBattery() async {
    try {
      _batteryPercent = await battery?.call();
    } catch (_) {
      _batteryPercent = null;
    }
  }

  GroupApi _api(StoredMembership m) => GroupApi(m.server, client: client, token: m.token);
}
