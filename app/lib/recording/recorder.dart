import 'dart:async';

import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/lift_rides.dart';
import 'position_source.dart';

/// Records the open session: takes fixes, stores them, and knows what is going on.
///
/// The database row decides what happens: whoever wants to pause or stop writes
/// that into the row, and the recorder follows ([sync]). So a command is never
/// lost with an isolate, and after the process was killed the recorder simply
/// carries on with whatever session is open.
class Recorder {
  Recorder({required this.db, required this.source, this.now = _utcNow, this.onStatus});

  final AppDb db;
  final PositionSource source;
  final DateTime Function() now;

  /// Called when recording was paused, resumed or stopped.
  final void Function(RecorderStatus status)? onStatus;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// A session untouched for this long is over; continuing it would join two days.
  static const staleAfter = Duration(hours: 3);
  static const _forgottenPause = Duration(hours: 6);
  static const _flushEveryTicks = 3;

  /// How long without a fix until the GPS is switched off and on again. Grows,
  /// because in a tunnel or a hut there is simply no signal.
  static const _silenceTicks = [60, 120, 240, 300];

  SessionRow? _session;
  RecorderStatus _status = RecorderStatus.idle;
  final List<TrackPoint> _points = [];
  int _stored = 0;
  LiveSegmenter _segmenter = LiveSegmenter();
  SkiMap _map = SkiMap.empty();
  Map<String, List<int>> _ownSeconds = const {};
  Map<String, LiftTime> _groupTimes = const {};

  StreamSubscription<TrackPoint>? _gps;
  int _ticks = 0;
  int _silentTicks = 0;
  int _restarts = 0;
  int? _lastGoodFixTick;
  int _olderFixes = 0;
  Duration _clockShift = Duration.zero;
  double? _pressure;
  int _pressureTick = 0;
  int _ridesFor = -1;

  /// Why the last write failed, until one succeeds again. Fixes stay in memory.
  Object? storageError;

  RecorderStatus get status => _status;
  SessionRow? get session => _session;
  TrackPoint? get last => _points.lastOrNull;
  Activity get activity {
    if (_status != RecorderStatus.recording) return const Activity(kind: ActivityKind.unknown);
    final kind = _segmenter.activity;
    final segment = _segmenter.current;
    // The two may disagree for a moment, while it is not yet clear what begins.
    final same = switch (kind) {
      ActivityKind.lift => segment?.kind == SegmentKind.lift,
      ActivityKind.run => segment?.kind == SegmentKind.run,
      _ => false,
    };
    return same
        ? Activity(
            kind: kind,
            featureId: segment!.featureId,
            featureName: segment.featureName,
            since: segment.start,
          )
        : Activity(kind: kind);
  }

  static const _aliveKey = 'recorder.alive';
  static const _pausedKey = 'recorder.pausedAt';

  /// Whether [session] was left open so long ago that it must not be continued.
  static bool isStale(AppDb db, SessionRow session, DateTime now) {
    final alive = db.getJson(_aliveKey) as int? ?? 0;
    final seen = [
      alive,
      session.start.millisecondsSinceEpoch,
      db.lastPointTime(session.key)?.millisecondsSinceEpoch ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    return now.millisecondsSinceEpoch - seen > staleAfter.inMilliseconds;
  }

  /// Follows the database: starts, pauses, resumes or ends.
  void sync() {
    final open = db.openSession();
    if (_session != null && open?.key != _session!.key && !_finish()) return;
    if (open == null) return;
    if (_session == null) _load(open);
    final wanted = open.state == SessionState.recording
        ? RecorderStatus.recording
        : RecorderStatus.paused;
    if (wanted == _status) return;
    _status = wanted;
    if (wanted == RecorderStatus.recording) {
      db.putJson(_pausedKey, null);
      _restarts = 0;
      _startGps();
    } else {
      if (db.getJson(_pausedKey) == null) {
        db.putJson(_pausedKey, now().millisecondsSinceEpoch);
      }
      _stopGps();
      _flush();
    }
    _keepAlive();
    onStatus?.call(_status);
  }

  void pause() => _command(SessionState.paused);
  void resume() => _command(SessionState.recording);
  void stop() => _command(SessionState.finished);

  void _command(SessionState state) {
    final s = _session;
    if (s == null) return;
    db.setState(s.key, state);
    sync();
  }

  void _load(SessionRow session) {
    _session = session;
    _points
      ..clear()
      ..addAll(db.points(session.key));
    _stored = _points.length;
    _ownSeconds = db.ownLiftSeconds();
    _groupTimes = db.groupLiftTimes();
    _ridesFor = -1;
    _segmenter = LiveSegmenter(map: _map);
    _points.forEach(_segmenter.add);
  }

  /// Uses new map data. Earlier lifts of the day get their names as well.
  void setMap(SkiMap map) {
    _map = map;
    _segmenter.map = map;
    _groupTimes = db.groupLiftTimes();
    _ridesFor = -1;
  }

  /// False when the last fixes could not be written; [sync] then tries again.
  bool _finish() {
    final s = _session!;
    _stopGps();
    if (!_flush()) return false;
    // Provisional; the history computes it again with the final algorithm.
    final segments = _segmenter.segments;
    db.setAnalysis(
      s.key,
      detection: 0,
      stats: computeStats(_points, segments),
      segments: segments,
      areaName: _map.isEmpty ? null : areaOf(_points, _map)?.name,
    );
    _storeRides(segments);
    db.finishSession(s.key);
    _session = null;
    _points.clear();
    _status = RecorderStatus.idle;
    onStatus?.call(_status);
    return true;
  }

  // -------------------------------------------------------------------- GPS

  void _startGps() {
    _gps?.cancel();
    _silentTicks = 0;
    _gps = source.fixes().listen(
      _onFix,
      // Location switched off, permission gone or the system hiccuped: try again.
      onError: (_) => _gpsBroken(),
      onDone: _gpsBroken,
      cancelOnError: false,
    );
  }

  void _gpsBroken() {
    final limit = _silenceLimit;
    if (_silentTicks < limit - 10) _silentTicks = limit - 10;
  }

  int get _silenceLimit =>
      _silenceTicks[_restarts < _silenceTicks.length ? _restarts : _silenceTicks.length - 1];

  void _stopGps() {
    _gps?.cancel();
    _gps = null;
    _lastGoodFixTick = null;
  }

  void _onFix(TrackPoint raw) {
    if (_status != RecorderStatus.recording) return;
    _silentTicks = 0;
    _restarts = 0;
    if ((raw.accuracy ?? 0) <= 50) _lastGoodFixTick = _ticks;

    var time = raw.time.add(_clockShift);
    final previous = last;
    if (previous != null && !time.isAfter(previous.time)) {
      // A repeated or late fix. If it goes on, an earlier fix carried a wrong
      // time from the future; then continue right behind it instead of
      // throwing everything away until the clock catches up.
      if (++_olderFixes < 30) return;
      time = previous.time.add(const Duration(seconds: 1));
      _clockShift = time.difference(raw.time);
    }
    _olderFixes = 0;
    final point = TrackPoint(
      time: time,
      lat: raw.lat,
      lon: raw.lon,
      ele: raw.ele,
      speed: raw.speed,
      accuracy: raw.accuracy,
      pressure: raw.pressure ?? (_ticks - _pressureTick <= 10 ? _pressure : null),
    );
    _points.add(point);
    _segmenter.add(point);
  }

  void onPressure(double hPa) {
    _pressure = hPa;
    _pressureTick = _ticks;
  }

  // ------------------------------------------------------------------- time

  /// To be called once a second.
  void tick() {
    _ticks++;
    if (_ticks % _flushEveryTicks == 0) {
      _flush();
      try {
        // Normally announced by a message; this catches a lost one.
        sync();
      } catch (e) {
        storageError = e;
      }
    }
    if (_ticks % 30 == 0) _keepAlive();
    if (_status == RecorderStatus.recording) {
      if (++_silentTicks >= _silenceLimit) {
        _restarts++;
        _startGps();
      }
      if (_ticks % 60 == 0) _storeRides(_segmenter.segments);
    } else if (_status == RecorderStatus.paused && _ticks % 60 == 0) {
      final since = db.getJson(_pausedKey) as int?;
      if (since != null && now().millisecondsSinceEpoch - since > _forgottenPause.inMilliseconds) {
        stop();
      }
    }
  }

  void _keepAlive() {
    if (_session == null) return;
    try {
      db.putJson(_aliveKey, now().millisecondsSinceEpoch);
    } catch (e) {
      storageError = e;
    }
  }

  /// Writes what is not stored yet. After a failure everything stays in memory
  /// and the next call tries again.
  bool _flush() {
    final s = _session;
    if (s == null || _stored == _points.length) return true;
    try {
      db.addPoints(s.key, _stored, _points.sublist(_stored));
      _stored = _points.length;
      storageError = null;
      return true;
    } catch (e) {
      storageError = e;
      return false;
    }
  }

  void _storeRides(List<Segment> segments) {
    final s = _session;
    if (s == null || _map.isEmpty || segments.length == _ridesFor) return;
    _ridesFor = segments.length;
    // The newest segment may still be going on; the history adds it later.
    final done = segments.take(segments.length - 1).toList();
    try {
      db.setLiftRides(s.key, completeLiftRides(done, _points, _map));
    } catch (e) {
      storageError = e;
    }
  }

  // -------------------------------------------------------------- live view

  TrackStats _stats = const TrackStats();
  int _statsTick = -1000;
  int _statsPause = 1;

  LiveSnapshot snapshot() {
    final s = _session;
    if (s == null) return const LiveSnapshot(status: RecorderStatus.idle);
    final segments = _segmenter.segments;
    // Going through a whole day takes a while; never spend more than about 2 %
    // of the time on it.
    if (_ticks - _statsTick >= _statsPause) {
      final watch = Stopwatch()..start();
      _stats = computeStats(_points, segments);
      _statsPause = 1 + watch.elapsedMilliseconds ~/ 20;
      _statsTick = _ticks;
    }
    final at = last;
    final recording = _status == RecorderStatus.recording;
    final activity = this.activity;
    final lift = activity.kind == ActivityKind.lift ? _map.liftById[activity.featureId] : null;
    final progress = lift == null || at == null
        ? null
        : liftProgress(
            lift,
            at.geo,
            now(),
            rideSeconds: estimateLiftRide(
              lift,
              ownSeconds: _ownSeconds[lift.id] ?? const [],
              group: _groupTimes[lift.id],
            ).seconds,
          );
    return LiveSnapshot(
      status: _status,
      sessionId: s.id,
      startedAt: s.start,
      last: at,
      stats: _stats,
      activity: activity,
      segments: segments,
      slopeDeg: recording && activity.kind == ActivityKind.run
          ? liveSlopeDeg(_points.sublist(_points.length > 60 ? _points.length - 60 : 0))
          : null,
      liftFraction: progress?.fraction,
      liftTopAt: progress?.topAt,
      gpsOk: _lastGoodFixTick != null && _ticks - _lastGoodFixTick! <= 15,
      saveFailed: storageError != null,
      pointCount: _points.length,
    );
  }

  /// Stops without ending the session, so that it can be continued later.
  void dispose() {
    _stopGps();
    _flush();
  }
}
