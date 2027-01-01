import 'dart:async';

import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/lift_rides.dart';
import '../group/help_outbox.dart';
import 'position_source.dart';
import 'ski_times.dart';

/// Something to tell the person while no screen is open.
enum RecorderNotice {
  /// Moving again, but recording is still paused.
  stillPaused,

  /// Nobody pressed stop, so the recorder ended the session.
  savedByItself,
}

/// Records the open session: takes fixes, stores them, and knows what is going on.
///
/// The database row decides what happens: whoever wants to pause or stop writes
/// that into the row, and the recorder follows ([sync]). So a command is never
/// lost with an isolate, and after the process was killed the recorder simply
/// carries on with whatever session is open.
class Recorder {
  Recorder({
    required this.db,
    required this.source,
    this.now = _utcNow,
    this.onStatus,
    this.onNotice,
  });

  final AppDb db;
  final PositionSource source;
  final DateTime Function() now;

  /// Called when recording was paused, resumed or stopped.
  final void Function(RecorderStatus status)? onStatus;

  final void Function(RecorderNotice notice)? onNotice;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// A session untouched for this long is over; continuing it would join two days.
  static const staleAfter = Duration(hours: 3);
  static const _forgottenPause = Duration(hours: 6);
  static const _forgottenStop = Duration(hours: 3);
  static const _skiTimeRest = Duration(hours: 1);
  static const _flushEveryTicks = 3;

  /// With only the rough location allowed, Android moves every fix by a kilometre or more
  /// and says so. That is no place to draw, count or show to friends.
  static const _maxErrorM = 500;

  /// While paused, a short look every few minutes whether the person has moved on.
  /// By GPS, because positions from the mobile network are off by a kilometre or
  /// more in the mountains.
  static const _peekAfter = Duration(minutes: 20);
  static const _peekEveryTicks = 180;
  static const _peekTicks = 20;
  static const _askAgainTicks = 1800;
  static const _movedOnM = 400;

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
  int? _lastTick;
  int _olderFixes = 0;
  Duration _clockShift = Duration.zero;
  double? _pressure;
  int _pressureTick = 0;
  int _ridesFor = -1;
  DateTime? _movedAt;
  TrackPoint? _movingFrom;
  StreamSubscription<TrackPoint>? _peek;
  int _peekUntil = 0;
  void Function()? _onPeekOver;
  int _nextPeek = 0;
  GeoPoint? _pausedPlace;
  bool _endingByItself = false;

  /// Why the last write failed, until one succeeds again. Fixes stay in memory.
  Object? storageError;

  RecorderStatus get status => _status;
  SessionRow? get session => _session;
  TrackPoint? get last => _points.lastOrNull;

  /// The seconds since [last] came from the GPS. Null when it is a stored one, as in
  /// a session that goes on. Its time does not tell: the phone's clock may be wrong.
  int? get lastAge => _lastTick == null ? null : _ticks - _lastTick!;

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
            down: segment.isRideDown,
          )
        : Activity(kind: kind);
  }

  static const _aliveKey = 'recorder.alive';
  static const _pausedKey = 'recorder.pausedAt';

  /// Whether [session] was left open so long ago that it must not be continued.
  /// A call for help goes on being sent while recording, so that is continued.
  static bool isStale(AppDb db, SessionRow session, DateTime now) {
    if (HelpOutbox.isOut(db, now)) return false;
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
      _movedAt = now();
      _startGps();
    } else {
      if (db.getJson(_pausedKey) == null) {
        db.putJson(_pausedKey, now().millisecondsSinceEpoch);
      }
      _stopGps();
      _pausedPlace = last?.geo;
      _nextPeek = 0;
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
    // Read first: if that fails, what is in memory must stay as it is.
    final stored = db.points(session.key);
    _session = session;
    _points
      ..clear()
      ..addAll(stored);
    _lastTick = null;
    _stored = _points.length;
    _ownSeconds = db.ownLiftSeconds();
    _groupTimes = db.groupLiftTimes();
    _ridesFor = -1;
    _segmenter = LiveSegmenter(map: _map);
    _points.forEach(_segmenter.add);
  }

  SkiMap get map => _map;

  int rideSeconds(Lift lift) => estimateLiftRide(
    lift,
    ownSeconds: _ownSeconds[lift.id] ?? const [],
    group: _groupTimes[lift.id],
  ).seconds;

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
    db.skiTimeDone(now());
    final segments = _segmenter.segments;
    // A day at home that nobody asked to record.
    final empty =
        _endingByItself &&
        db.startedByItself(s) &&
        !hasSkiing(segments) &&
        !hasSkiing(segmentTrack(_points));
    if (empty) {
      db.deleteSession(s.id);
    } else {
      _storeRides(segments);
      db.finishSession(s.key);
      var points = _points;
      if (_endingByItself && db.startedByItself(s)) {
        // The hour of rest before the end is no part of the day.
        final end = _movedUntil(segments);
        if (end != null && db.cut(s.id, _points.first.time, end)) {
          points = [
            for (final p in _points)
              if (!p.time.isAfter(end)) p,
          ];
        }
      }
      // Provisional; the history computes it again with the final algorithm.
      db.setAnalysis(
        s.key,
        detection: 0,
        stats: computeStats(points, segments),
        segments: [
          for (final x in segments)
            if (!x.end.isAfter(points.last.time)) x,
        ],
        areaName: _map.isEmpty ? null : areaOf(points, _map)?.name,
      );
    }
    final saved = _points.isNotEmpty && !empty;
    _session = null;
    _points.clear();
    _stored = 0;
    _status = RecorderStatus.idle;
    if (_endingByItself && saved) onNotice?.call(RecorderNotice.savedByItself);
    _endingByItself = false;
    onStatus?.call(_status);
    return true;
  }

  // -------------------------------------------------------------------- GPS

  void _startGps() {
    _endPeek();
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

  /// Whoever asked while only the rough location was allowed goes on getting that one.
  void restartGps() {
    if (_status == RecorderStatus.recording) _startGps();
  }

  void _gpsBroken() {
    final limit = _silenceLimit;
    if (_silentTicks < limit - 10) _silentTicks = limit - 10;
  }

  int get _silenceLimit =>
      _silenceTicks[_restarts < _silenceTicks.length ? _restarts : _silenceTicks.length - 1];

  void _stopGps() {
    _endPeek();
    _gps?.cancel();
    _gps = null;
    _lastGoodFixTick = null;
    _lastTick = null;
  }

  void _onFix(TrackPoint raw) {
    if (_status != RecorderStatus.recording) return;
    _silentTicks = 0;
    _restarts = 0;
    if ((raw.accuracy ?? 0) > _maxErrorM) return;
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
    _lastTick = _ticks;
    _segmenter.add(point);
    _noteMovement(point);
  }

  /// Faster than on foot over a minute: a lift, a run or the way home by car.
  void _noteMovement(TrackPoint p) {
    if ((p.accuracy ?? 0) > 50) return;
    final from = _movingFrom;
    final seconds = from == null ? 0 : p.time.difference(from.time).inSeconds;
    if (from != null && seconds < 60) return;
    _movingFrom = p;
    if (from != null && _faster(from, p)) _movedAt = now();
  }

  static bool _faster(TrackPoint from, TrackPoint to) =>
      distanceM(from.geo, to.geo) > to.time.difference(from.time).inSeconds * 1.7;

  /// The end of the last lift, run or ride home.
  DateTime? _movedUntil(List<Segment> segments) {
    final skied = segments.where((s) => s.kind != SegmentKind.rest).lastOrNull?.end;
    TrackPoint? to;
    for (final p in _points.reversed) {
      if (skied != null && !p.time.isAfter(skied)) break;
      if ((p.accuracy ?? 0) > 50) continue;
      if (to != null && to.time.difference(p.time).inSeconds < 60) continue;
      if (to != null && _faster(p, to)) return to.time;
      to = p;
    }
    return skied;
  }

  /// A short look at the GPS while it is not recording, until the first good fix,
  /// which is not stored. Without one [onNone] gets the best of the others. Recording
  /// ends it: the GPS has room for one listener only.
  void peek(
    void Function(TrackPoint fix) onFix, {
    int seconds = _peekTicks,
    void Function(TrackPoint? best)? onNone,
  }) {
    if (_status == RecorderStatus.recording || _peek != null) return;
    TrackPoint? best;
    _peekUntil = _ticks + seconds;
    _onPeekOver = () => onNone?.call(best);
    _peek = source.fixes().listen(
      (p) {
        if ((p.accuracy ?? 0) > 50) {
          if (best == null || p.accuracy! <= best!.accuracy!) best = p;
          return;
        }
        _endPeek();
        onFix(p);
      },
      onError: (_) {},
      cancelOnError: false,
    );
  }

  void _peekWhilePaused() {
    if (_peek != null || _ticks < _nextPeek) return;
    final since = _pausedSince;
    if (since == null || now().difference(since) < _peekAfter) return;
    _nextPeek = _ticks + _peekEveryTicks;
    peek(_onPeek);
  }

  void _onPeek(TrackPoint p) {
    final from = _pausedPlace ??= p.geo;
    if (distanceM(from, p.geo) < _movedOnM) return;
    _pausedPlace = p.geo;
    _nextPeek = _ticks + _askAgainTicks;
    onNotice?.call(RecorderNotice.stillPaused);
  }

  void _endPeek() {
    _peek?.cancel();
    _peek = null;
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
    if (_peek != null && _ticks >= _peekUntil) {
      _endPeek();
      _onPeekOver?.call();
    }
    if (_status == RecorderStatus.recording) {
      if (++_silentTicks >= _silenceLimit) {
        _restarts++;
        _startGps();
      }
      if (_ticks % 60 == 0) _storeRides(_segmenter.segments);
    }
    try {
      if (_status == RecorderStatus.paused) _peekWhilePaused();
      if (_status != RecorderStatus.idle && _ticks % 60 == 0 && _stopForgotten()) {
        _endingByItself = true;
        stop();
      }
    } catch (e) {
      storageError = e;
    }
  }

  DateTime? get _pausedSince {
    final since = db.getJson(_pausedKey) as int?;
    return since == null ? null : DateTime.fromMillisecondsSinceEpoch(since, isUtc: true);
  }

  /// Nobody wants to find a night in the hotel in their ski day, or to be on the
  /// group's map all night.
  bool _stopForgotten() {
    final time = now();
    // My call for help is sent again and again only while recording.
    if (HelpOutbox.isOut(db, time)) return false;
    final paused = _status == RecorderStatus.paused ? _pausedSince : null;
    if (paused != null && time.difference(paused) > _forgottenPause) return true;

    DateTime? skiedUntil() =>
        _segmenter.segments.where((s) => s.kind != SegmentKind.rest).lastOrNull?.end;

    final skiTimeEnd = db.skiTimeEnd(_session!);
    if (skiTimeEnd != null && !time.isBefore(skiTimeEnd)) {
      final active = paused ?? skiedUntil() ?? _session!.start;
      if (time.difference(active) > _skiTimeRest) return true;
    }

    final local = time.toLocal();
    if (local.hour >= 17 || local.hour < 8) {
      // Also the slow ones, which [_noteMovement] takes for walking.
      final skied = skiedUntil();
      var active = paused ?? _movedAt ?? _session!.start;
      if (paused == null && skied != null && skied.isAfter(active)) active = skied;
      if (time.difference(active) > _forgottenStop) return true;
    }
    // Four in the morning ends every day, except one that has only just begun.
    var four = DateTime(local.year, local.month, local.day, 4);
    if (four.isAfter(local)) four = DateTime(local.year, local.month, local.day - 1, 4);
    return _session!.start.isBefore(four.subtract(const Duration(hours: 6)));
  }

  void _keepAlive() {
    if (_session == null) return;
    try {
      db.putJson(_aliveKey, now().millisecondsSinceEpoch);
      if (_stored == _points.length) storageError = null;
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
      if (db.addPoints(s.key, _stored, _points.sublist(_stored))) {
        _stored = _points.length;
      } else {
        _load(s);
      }
      storageError = null;
      return true;
    } catch (e) {
      storageError = e;
      return false;
    }
  }

  void _storeRides(List<Segment> segments) {
    final s = _session;
    if (s == null || _map.isEmpty || segments.isEmpty || segments.length == _ridesFor) return;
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
            // Not from now on: without GPS the ride goes on all the same.
            at.time,
            rideSeconds: rideSeconds(lift),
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
          ? liveSlopeDeg(
              _points.sublist(_points.length > 60 ? _points.length - 60 : 0),
              heights: _map.heights,
            )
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
