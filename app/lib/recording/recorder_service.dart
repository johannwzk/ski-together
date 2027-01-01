import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/saved_days.dart';
import '../data/settings_store.dart';
import '../group/group_api.dart';
import '../group/help_outbox.dart';
import '../map/map_repository.dart';
import '../ui/format.dart';
import '../ui/language.dart';
import '../ui/strings.dart';
import 'accident_watch.dart';
import 'battery_saver.dart';
import 'blocked_positions.dart';
import 'group_news.dart';
import 'help_place.dart';
import 'live_message.dart';
import 'permissions.dart';
import 'position_sharer.dart';
import 'position_source.dart';
import 'recorder.dart';
import 'recorder_notices.dart';
import 'recorder_texts.dart';
import 'recording_notice.dart';
import 'ski_times.dart';

/// Messages from the screens to the recorder.
abstract final class RecorderMessage {
  /// The session's row, the group or the settings changed.
  static const sync = 'sync';

  /// A screen is looking; repeated every few seconds while it is.
  static const watch = 'watch';

  /// Like [watch], but send everything once.
  static const full = 'full';

  /// New map cells are on the phone.
  static const map = 'map';

  /// The answer to [watch] while nothing is recorded.
  static const here = 'here';
}

/// Runs the foreground service. Android gives it its own isolate, which lives on
/// when the app is swiped away and is started again when the process was killed.
@pragma('vm:entry-point')
void recorderEntryPoint() => FlutterForegroundTask.setTaskHandler(RecorderTask());

class RecorderTask extends TaskHandler {
  static const _pauseButton = 'pause';
  static const _resumeButton = 'resume';

  /// There is no "Stop": too easy to hit in a pocket, and it cannot be undone.
  static NotificationButton button({required bool paused}) => paused
      ? NotificationButton(id: _resumeButton, text: S.resume)
      : NotificationButton(id: _pauseButton, text: S.pause);

  static const _watchSeconds = 15;
  static const _notifyEverySeconds = 15;

  /// Every update makes the system do some work, so the numbers of the day wait.
  static const _sameTitleSeconds = 30;

  /// How often my call for help is tried again without reception.
  static const _helpEverySeconds = 10;
  static const _skiTimeEverySeconds = 30;

  /// Until the parts of the map that did not load are asked for again.
  static const _mapAgainSeconds = 120;

  late final AppDb _db;
  late final Recorder _recorder;
  late final PositionSharer _sharer;
  late final GroupNews _news;
  late final HelpOutbox _help;
  late final HelpPlace _helpPlace;
  late final MapRepository _maps;
  late final BatterySaver _saver;
  late final _accident = AccidentWatch(recorder: _recorder, sharing: () => _sharer.isSharing);
  final _encoder = LiveEncoder();
  final _client = phoneClient();
  late final _notices = RecorderNotices(onContinue: () => _recorder.resume());
  late final _blocked = BlockedPositions(
    find: const RecordingPermissions().noPositions,
    onChange: _onBlocked,
  );
  Timer? _timer;
  StreamSubscription<BarometerEvent>? _barometer;
  int _tick = 0;
  int _watchedUntil = 0;
  int _nextNotification = 0;
  final _notice = RecordingNotice();
  String? _shownTitle;
  String? _shownText;
  int _shownTick = 0;
  KeptHelp? _keptHelp;
  GeoPoint? _mapCenter;
  bool _loadingMap = false;
  bool _heightsMissing = false;
  int _nextMapTry = 0;
  Units _units = Units.metric;
  bool _ready = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _db = AppDb.open(await AppDb.defaultPath());
    _maps = MapRepository(dir: await MapRepository.defaultDir(), client: _client);
    _recorder = Recorder(
      db: _db,
      source: PositionSource.forPlatform(),
      onStatus: _onStatus,
      onNotice: _notices.showRecorder,
    );
    _saver = BatterySaver(
      db: _db,
      recorder: _recorder,
      onShow: _notices.showBatterySaver,
      onClear: _notices.clearBatterySaver,
    )..listen();
    _sharer = PositionSharer(
      db: _db,
      recorder: _recorder,
      client: _client,
      battery: () => Battery().batteryLevel,
      batterySaver: () => _saver.stopsGps,
      possibleAccident: () => _accident.possible,
      onSent: (news) => _news.onPositionSent(news),
    );
    _help = HelpOutbox(db: _db, client: _client);
    _helpPlace = HelpPlace(db: _db, recorder: _recorder, sharer: _sharer, help: _help);
    _news = GroupNews(
      db: _db,
      recorder: _recorder,
      client: _client,
      help: _help,
      watched: () => _tick < _watchedUntil,
      notices: _notices,
    );
    _ready = true;
    _readSettings();

    var open = _db.openSession();
    final skiTime = _db.skiTimeAt(timestamp);
    if (open != null &&
        (starter == TaskStarter.system || skiTime) &&
        Recorder.isStale(_db, open, timestamp)) {
      _db.finishLeftOpen(open);
      open = null;
    }
    final record = open != null || skiTime;
    if (!record && !_callIsOut) {
      await FlutterForegroundTask.stopService();
      return;
    }
    if (open == null && skiTime) _startSkiTime(timestamp);
    _recorder.sync();
    _keepHelp();
    if (!record) _notifyHelp();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _startSkiTime(DateTime now) {
    _db.startSkiTime(now);
    _notices.showSkiTime(_db.skiTimes!);
  }

  bool get _callIsOut => HelpOutbox.isOut(_db, DateTime.now().toUtc());

  /// For the notice that the phone has stopped the app.
  void _keepHelp() {
    final help = !_callIsOut
        ? KeptHelp.none
        : _recorder.status == RecorderStatus.idle
        ? KeptHelp.only
        : KeptHelp.also;
    if (help != _keptHelp) _notices.keepHelp(_keptHelp = help);
  }

  void _readSettings() {
    _units = readSettings(_db).units;
    language = recorderLanguage(_db);
    _notices.setTexts();
    _nextNotification = 0;
  }

  void _onTick() {
    _tick++;
    _recorder.tick();
    final idle = _recorder.status == RecorderStatus.idle;
    if (idle && !_stayForHelp()) return;
    _sharer.tick();
    _helpPlace.tick();
    _news.tick();
    if (_tick % _helpEverySeconds == 0) {
      if (_help.pending) unawaited(_help.deliver());
      _keepHelp();
    }
    // After the call for help, which must go out whatever happens to them.
    _accident.tick();
    _saver.tick();
    if (!idle) {
      _followMap();
      if (_tick < _watchedUntil) _publish();
    }
    if (_tick >= _nextNotification) _notify();
  }

  /// While nothing is recorded only my call for help keeps the service up. False
  /// when it is over or a recording has begun.
  bool _stayForHelp() {
    if (!_callIsOut) {
      // A recording may have begun in the same moment.
      if (_db.openSession() == null) {
        _stop();
      } else {
        _recorder.sync();
      }
      return false;
    }
    final now = DateTime.now().toUtc();
    // The alarm leaves a service alone that runs already.
    if (_tick % _skiTimeEverySeconds != 0 || !_db.skiTimeAt(now)) return true;
    _startSkiTime(now);
    _recorder.sync();
    return false;
  }

  void _stop() {
    if (!(_timer?.isActive ?? false)) return;
    _timer!.cancel();
    unawaited(FlutterForegroundTask.stopService());
  }

  void _publish() => FlutterForegroundTask.sendDataToMain(_encoder.encode(_recorder.snapshot()));

  void _onStatus(RecorderStatus status) {
    _publish();
    _notices.clearPaused();
    if (status == RecorderStatus.idle) {
      _notices.clearSkiTime();
      _notices.clearBatterySaver();
      unawaited(_barometer?.cancel());
      _barometer = null;
      if (!_callIsOut) return _stop();
    } else {
      _barometer ??= _listenToBarometer();
    }
    _keepHelp();
    _notify();
  }

  // ------------------------------------------------------------ notification

  void _notify() {
    _nextNotification = _tick + _notifyEverySeconds;
    if (_recorder.status == RecorderStatus.idle) return _notifyHelp();
    final live = _recorder.snapshot();
    final paused = live.status == RecorderStatus.paused;
    final blocked = live.gpsOk || paused
        ? null
        : _blocked.issue ?? (_saver.stopsGps ? RecordingIssue.batterySaver : null);
    // Always asked, because it follows the ride.
    final fine = _notice.look(
      live,
      map: _recorder.map,
      rideSeconds: _recorder.rideSeconds,
      units: _units,
    );
    final numbers = dayNumbers(live.stats, _units);
    final (title, text) = _recorder.storageError != null
        ? (S.noticeSaveFailed, numbers)
        : paused
        ? (S.noticePaused, numbers)
        : blocked != null
        ? (S.noticeNotRecording, S.issueTitles[blocked]!)
        : live.gpsOk
        ? fine
        : (S.noticeNoGps, numbers);
    if (!paused) unawaited(_blocked.look(gpsOk: live.gpsOk));
    _show(title, text, [button(paused: paused)]);
  }

  void _notifyHelp() {
    final call = _help.read();
    if (call == null) return;
    // Soon, since somebody may be waiting for it.
    if (_help.pending) _nextNotification = _tick + 1;
    final (title, text) = helpNoticeText(call, _units);
    _show(title, text, const []);
  }

  void _show(String title, String text, List<NotificationButton> buttons) {
    final shown = '$language$title$text';
    if (shown == _shownText) return;
    if (title == _shownTitle && _tick < _shownTick + _sameTitleSeconds) return;
    _shownTitle = title;
    _shownText = shown;
    _shownTick = _tick;
    unawaited(
      FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
        notificationButtons: buttons,
      ),
    );
  }

  void _onBlocked() {
    final session = _recorder.session;
    if (session == null) return;
    final issue = _blocked.issue;
    if (issue == null) _recorder.restartGps();
    // Who started by hand has seen the warning on the screen.
    if (_db.startedByItself(session)) {
      final times = _db.skiTimes;
      if (issue != null) {
        _notices.showNotRecording(issue);
      } else if (times != null) {
        _notices.showSkiTime(times);
      } else {
        _notices.clearSkiTime();
      }
    }
    _notify();
  }

  @override
  void onNotificationButtonPressed(String id) {
    if (!_ready) return;
    switch (id) {
      case _pauseButton:
        _recorder.pause();
      case _resumeButton:
        _recorder.resume();
    }
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();

  @override
  void onNotificationDismissed() {
    // Android 14 lets it be swiped away. It is how one sees that it records.
    _shownTitle = _shownText = null;
    _notify();
  }

  // --------------------------------------------------------------------- map

  /// Keeps the lifts and pistes around me loaded, also while no screen is open.
  void _followMap() {
    final at = _recorder.last?.geo;
    if (at == null || _loadingMap || _tick < _nextMapTry) return;
    if (_mapCenter case final center? when distanceM(center, at) < 4000) {
      if (_heightsMissing) unawaited(_loadHeights(center));
      return;
    }
    unawaited(_loadMap(at));
  }

  /// Bad reception may bring the lifts and pistes but not the heights.
  Future<void> _loadHeights(GeoPoint center) async {
    _loadingMap = true;
    try {
      await _addHeights(center);
    } catch (_) {
      // Tried again, as when nothing arrived.
    } finally {
      if (_heightsMissing) _nextMapTry = _tick + _mapAgainSeconds;
      _loadingMap = false;
    }
  }

  Future<void> _addHeights(GeoPoint center) async {
    final near = mapCellsAround(center, radiusM: 6000);
    if (await _maps.refreshHeights(near)) {
      _recorder.setMap(await _maps.cachedCells(mapCellsAround(center)));
    }
    _heightsMissing = !_maps.hasHeights(near);
  }

  Future<void> _loadMap(GeoPoint at) async {
    _loadingMap = true;
    final cells = mapCellsAround(at);
    try {
      _recorder.setMap(await _maps.cachedCells(cells));
      if (await _maps.refresh(cells)) _recorder.setMap(await _maps.cachedCells(cells));
      await _addHeights(at);
      final complete = _maps.hasAll(cells);
      if (complete) _mapCenter = at;
      if (!complete || _heightsMissing) _nextMapTry = _tick + _mapAgainSeconds;
    } catch (_) {
      _nextMapTry = _tick + _mapAgainSeconds;
    } finally {
      _loadingMap = false;
    }
  }

  // ------------------------------------------------------------------ others

  StreamSubscription<BarometerEvent> _listenToBarometer() =>
      barometerEventStream(samplingPeriod: const Duration(seconds: 1)).listen(
        (e) => _recorder.onPressure(e.pressure),
        // Many phones have none.
        onError: (_) {},
        cancelOnError: true,
      );

  @override
  void onReceiveData(Object data) {
    if (!_ready) return;
    switch (data) {
      case RecorderMessage.sync:
        _readSettings();
        _sharer.reload();
        _recorder.sync();
      case RecorderMessage.full:
        _encoder.reset();
        _watchedUntil = _tick + _watchSeconds;
        // Else the screens would take it for the end of a recording.
        if (_recorder.status != RecorderStatus.idle) _publish();
      case RecorderMessage.watch:
        _watchedUntil = _tick + _watchSeconds;
        if (_recorder.status == RecorderStatus.idle) {
          FlutterForegroundTask.sendDataToMain(RecorderMessage.here);
        }
      case RecorderMessage.map:
        _mapCenter = null;
        _nextMapTry = 0;
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _timer?.cancel();
    await _barometer?.cancel();
    if (_ready) {
      _saver.dispose();
      _accident.dispose();
    }
    _client.close();
    if (_ready) {
      _recorder.dispose();
      _db.close();
      // The day may be over without anybody opening the app.
      await saveDaysOffThread(_db.path);
    }
  }
}

/// What the notification says while the service runs only for my [call] for help.
(String, String) helpNoticeText(MyHelp call, Units units) {
  final sent = call.sentAt;
  return call.ended
      ? (S.noticeMyHelpOver, S.noticeMyHelpOverText)
      : sent == null
      ? (S.noticeMyHelpNotSent, S.noticeMyHelpNotSentText)
      : (S.noticeMyHelpSent(Fmt(units).time(sent)), S.noticeMyHelpSentText);
}
