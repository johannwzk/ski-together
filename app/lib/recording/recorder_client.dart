import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../group/help_outbox.dart';
import 'live_message.dart';
import 'permissions.dart';
import 'position_source.dart';
import 'recorder.dart';
import 'recorder_host.dart';
import 'recorder_service.dart';
import 'ski_times.dart';

/// The screens' side of the recorder. Writes what is wanted into the database,
/// nudges the service, and makes sure that one is running while a session is open.
class RecorderClient with WidgetsBindingObserver implements RecorderController {
  RecorderClient({
    required this.db,
    required this.host,
    this.settings,
    this.permissions = const RecordingPermissions(),
    this.onSessionEnded,
    this.now = _utcNow,
    this.elsewhere = phonePosition,
  });

  final AppDb db;
  final RecorderHost host;
  final ValueListenable<AppSettings>? settings;
  final RecordingPermissions permissions;
  final void Function()? onSessionEnded;
  final DateTime Function() now;

  /// Where the phone is while nothing is recorded.
  final Stream<TrackPoint> Function() elsewhere;

  static DateTime _utcNow() => DateTime.now().toUtc();

  final _live = ValueNotifier(const LiveSnapshot(status: RecorderStatus.idle));

  /// [_live] as the recorder has it.
  var _recorded = const LiveSnapshot(status: RecorderStatus.idle);
  final _runs = ValueNotifier<bool?>(false);
  Timer? _heartbeat;
  DateTime? _lastMessage;
  bool _checking = false;

  /// My call for help changed during a check that may have looked before.
  bool _checkAgain = false;
  bool _helpOut = false;

  @override
  ValueListenable<LiveSnapshot> get live => _live;

  @override
  ValueListenable<bool?> get runs => _runs;

  /// Connects to a running recording, or continues one that was cut short.
  Future<void> init() async {
    host.listen(_onMessage);
    settings?.addListener(() => _show(_recorded));
    final binding = WidgetsBinding.instance..addObserver(this);
    final state = binding.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) await _onVisible();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onVisible());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _heartbeat?.cancel();
      _heartbeat = null;
    }
  }

  Future<void> _onVisible() async {
    _heartbeat ??= Timer.periodic(const Duration(seconds: 5), (_) => _check());
    _lastMessage = null;
    await _check();
    host.send(RecorderMessage.full);
  }

  /// The database says whether a recording should be running; this makes it so.
  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    _checkAgain = false;
    try {
      final open = db.openSession();
      if (open == null) {
        final live = _live.value;
        if (live.status == RecorderStatus.idle) {
          await _startSkiTime();
          return await _startForHelp();
        }
        if (live.saveFailed && await host.running) {
          // Stopped, but it still has points that it could not store so far.
          host.send(RecorderMessage.watch);
          return;
        }
        final session = db.session(live.sessionId!);
        if (session != null) db.finishSession(session.key);
        _ended();
        return;
      }
      if (await host.running) {
        await _watch();
      } else if (Recorder.isStale(db, open, now())) {
        db.finishLeftOpen(open);
        _ended();
      } else {
        _showStored(open);
        // Android ends an app whose location service starts without the permission.
        if (await permissions.blocker() == RecordingIssue.locationPermission) return;
        await host.start(paused: open.state == SessionState.paused);
        host.send(RecorderMessage.full);
      }
    } finally {
      final runs = await host.running;
      _checking = false;
      if (_checkAgain) {
        await _check();
      } else {
        _runs.value = runs;
      }
    }
  }

  /// The service is there, but its recorder may never have come up.
  Future<void> _watch() async {
    final silent = _lastMessage == null ? null : now().difference(_lastMessage!);
    _lastMessage ??= now();
    if (silent != null && silent > const Duration(seconds: 20)) {
      _lastMessage = null;
      await host.restart();
    }
    host.send(RecorderMessage.watch);
  }

  /// Without a recording my call for help needs the service all the same, which ends
  /// by itself once the call is over.
  Future<void> _startForHelp() async {
    if (db.openSession() != null || !HelpOutbox.isOut(db, now())) return;
    if (await host.running) return _watch();
    // Android ends an app whose location service starts without the permission.
    if (await permissions.blocker() == RecordingIssue.locationPermission) return;
    _lastMessage = null;
    await host.start(onlyHelp: true);
  }

  /// My call for help changed.
  void notifyHelp() {
    // From the background the service may not start, and it already runs.
    if (_heartbeat == null) return;
    final out = HelpOutbox.isOut(db, now());
    if (out && !_helpOut && _runs.value == false) _runs.value = null;
    _helpOut = out;
    // Not left to the next heartbeat: the phone may be locked by then.
    _checkAgain = _checking;
    unawaited(_check());
  }

  /// Usually the phone has started the recorder already. This is for the times it
  /// may not do so, and for switching the ski times on during the day.
  Future<void> _startSkiTime() async {
    if (!db.skiTimeAt(now()) || await host.running || await permissions.blocker() != null) return;
    db.startSkiTime(now());
    await _apply(RecorderStatus.recording);
  }

  /// The ski times were changed.
  Future<void> notifySkiTimes() => _check();

  void _onMessage(Object message) {
    _lastMessage = now();
    if (message is! Map) return;
    final next = decodeLive(message.cast(), _recorded);
    if (next == null) {
      host.send(RecorderMessage.full);
    } else if (next.status == RecorderStatus.idle) {
      _ended();
    } else {
      _show(next);
    }
  }

  void _show(LiveSnapshot live) {
    _recorded = live;
    final joins = settings?.value.joinShortBreaks ?? false;
    _live.value = joins ? live.withoutShortBreaks : live;
  }

  void _showStored(SessionRow session) {
    if (_live.value.sessionId == session.id) return;
    _show(
      LiveSnapshot(
        status: session.state == SessionState.paused
            ? RecorderStatus.paused
            : RecorderStatus.recording,
        sessionId: session.id,
        startedAt: session.start,
      ),
    );
  }

  void _ended() {
    _show(const LiveSnapshot(status: RecorderStatus.idle));
    onSessionEnded?.call();
  }

  /// Settings or group membership changed.
  void notifySync() => host.send(RecorderMessage.sync);

  void notifyMap() => host.send(RecorderMessage.map);

  @override
  Future<void> start() async {
    final issue = await permissions.blocker();
    if (issue != null) throw RecorderException(issue);
    final open = db.openSession();
    if (open == null) {
      final start = now();
      db.createSession(name: dayName(start), start: start);
    } else {
      db.setState(open.key, SessionState.recording);
    }
    await _apply(RecorderStatus.recording);
  }

  @override
  Future<void> pause() async {
    final open = db.openSession();
    if (open == null) return;
    db.setState(open.key, SessionState.paused);
    await _apply(RecorderStatus.paused);
  }

  @override
  Future<void> stop() async {
    final open = db.openSession();
    if (open == null) return;
    db.setState(open.key, SessionState.finished);
    db.skiTimeDone(now());
    // Else the regular check would take it for ended while the recorder has yet to answer.
    _checking = true;
    try {
      if (await host.running) {
        host.send(RecorderMessage.sync);
        if (!await _reached(RecorderStatus.idle)) {
          // The newest points exist only in the recorder. It ends the session itself
          // as soon as it can store them.
          if (_live.value.saveFailed) return;
          await host.stop();
        }
      }
      // Does nothing new when the recorder has done it already.
      db.finishSession(open.key);
      _ended();
    } finally {
      _checking = false;
      // My call for help may need the service that has just ended.
      unawaited(_check());
    }
  }

  Future<void> _apply(RecorderStatus wanted) async {
    final open = db.openSession();
    if (open == null) return;
    if (!await host.running) {
      _showStored(open);
      await host.start(paused: wanted == RecorderStatus.paused);
    }
    host
      ..send(RecorderMessage.sync)
      ..send(RecorderMessage.full);
    await _reached(wanted);
  }

  /// Waits until the recorder reports [status].
  Future<bool> _reached(RecorderStatus status) async {
    if (_live.value.status == status) return true;
    final done = Completer<bool>();
    void check() {
      if (_live.value.status == status && !done.isCompleted) done.complete(true);
    }

    _live.addListener(check);
    final result = await done.future.timeout(const Duration(seconds: 6), onTimeout: () => false);
    _live.removeListener(check);
    return result;
  }

  @override
  Future<List<RecordingIssue>> checkIssues() => permissions.check();

  @override
  Future<void> fixIssue(RecordingIssue issue) => permissions.fix(issue);

  @override
  Future<List<TrackPoint>> currentTrack() async {
    final open = db.openSession();
    if (open == null) return const [];
    return db.pointsOffThread(open.key);
  }

  @override
  Stream<TrackPoint> locate() {
    late final StreamController<TrackPoint> out;
    StreamSubscription<TrackPoint>? phone;
    TrackPoint? newest;
    void add(TrackPoint? p) {
      if (p == null || out.isClosed || (newest?.time.isAfter(p.time) ?? false)) return;
      if (!identical(p, newest)) out.add(newest = p);
    }

    void recorded() => add(_live.value.last);
    Future<void> listen() async {
      recorded();
      _live.addListener(recorded);
      if (_live.value.status == RecorderStatus.recording && _live.value.gpsOk) return;
      try {
        if (await permissions.blocker() == RecordingIssue.locationPermission) {
          return unawaited(out.close());
        }
        if (!out.hasListener) return;
        phone = elsewhere().listen(add, onError: (_) {});
      } catch (_) {
        unawaited(out.close());
      }
    }

    out = StreamController(
      onListen: () => unawaited(listen()),
      onCancel: () {
        _live.removeListener(recorded);
        return phone?.cancel();
      },
    );
    return out.stream;
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeat?.cancel();
  }
}
