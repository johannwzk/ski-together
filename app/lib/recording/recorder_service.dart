import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../data/settings_store.dart';
import '../group/group_api.dart';
import '../map/map_repository.dart';
import 'group_news.dart';
import 'live_message.dart';
import 'position_sharer.dart';
import 'position_source.dart';
import 'recorder.dart';
import 'recorder_notices.dart';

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
      ? const NotificationButton(id: _resumeButton, text: 'Continue')
      : const NotificationButton(id: _pauseButton, text: 'Pause');

  static const _watchSeconds = 15;
  static const _notifyEverySeconds = 20;

  late final AppDb _db;
  late final Recorder _recorder;
  late final PositionSharer _sharer;
  late final GroupNews _news;
  late final MapRepository _maps;
  final _encoder = LiveEncoder();
  final _client = phoneClient();
  late final _notices = RecorderNotices(onContinue: () => _recorder.resume());
  Timer? _timer;
  StreamSubscription<BarometerEvent>? _barometer;
  int _tick = 0;
  int _watchedUntil = 0;
  int _nextNotification = 0;
  String? _shownText;
  GeoPoint? _mapCenter;
  bool _loadingMap = false;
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
      onNotice: _notices.show,
    );
    _sharer = PositionSharer(
      db: _db,
      recorder: _recorder,
      client: _client,
      battery: () => Battery().batteryLevel,
      onSent: (news) => _news.onPositionSent(news),
    );
    _news = GroupNews(
      db: _db,
      recorder: _recorder,
      client: _client,
      watched: () => _tick < _watchedUntil,
      show: _notices.showMeet,
    );
    _ready = true;
    _units = readSettings(_db).units;

    final open = _db.openSession();
    if (open == null || starter == TaskStarter.system && Recorder.isStale(_db, open, timestamp)) {
      if (open != null) _db.finishSession(open.key);
      await FlutterForegroundTask.stopService();
      return;
    }
    _recorder.sync();
    _listenToBarometer();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    _tick++;
    _recorder.tick();
    if (_recorder.status == RecorderStatus.idle) return;
    _sharer.tick();
    _news.tick();
    _followMap();
    if (_tick < _watchedUntil) _publish();
    if (_tick >= _nextNotification) _notify();
  }

  void _publish() => FlutterForegroundTask.sendDataToMain(_encoder.encode(_recorder.snapshot()));

  void _onStatus(RecorderStatus status) {
    _publish();
    _notices.clearPaused();
    if (status == RecorderStatus.idle) {
      _timer?.cancel();
      unawaited(FlutterForegroundTask.stopService());
    } else {
      _notify();
    }
  }

  // ------------------------------------------------------------ notification

  void _notify() {
    // Every update makes the system do some work, so not each second.
    _nextNotification = _tick + _notifyEverySeconds;
    final live = _recorder.snapshot();
    final paused = live.status == RecorderStatus.paused;
    final title = _recorder.storageError != null
        ? 'Cannot save: free up storage'
        : paused
        ? 'Recording paused'
        : live.gpsOk
        ? 'Recording'
        : 'Recording, waiting for GPS';
    final text = notificationText(live.stats, _units);
    if ('$title$text' == _shownText) return;
    _shownText = '$title$text';
    unawaited(
      FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
        notificationButtons: [button(paused: paused)],
      ),
    );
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
    _shownText = null;
    _notify();
  }

  // --------------------------------------------------------------------- map

  /// Keeps the lifts and pistes around me loaded, also while no screen is open.
  void _followMap() {
    final at = _recorder.last?.geo;
    if (at == null || _loadingMap || _tick < _nextMapTry) return;
    if (_mapCenter != null && distanceM(_mapCenter!, at) < 4000) return;
    unawaited(_loadMap(at));
  }

  Future<void> _loadMap(GeoPoint at) async {
    _loadingMap = true;
    final cells = mapCellsAround(at);
    try {
      _recorder.setMap(await _maps.cachedCells(cells));
      if (await _maps.refresh(cells)) _recorder.setMap(await _maps.cachedCells(cells));
      _mapCenter = at;
    } catch (_) {
      _nextMapTry = _tick + 120;
    } finally {
      _loadingMap = false;
    }
  }

  // ------------------------------------------------------------------ others

  void _listenToBarometer() {
    _barometer = barometerEventStream(samplingPeriod: const Duration(seconds: 1)).listen(
      (e) => _recorder.onPressure(e.pressure),
      // Many phones have none.
      onError: (_) {},
      cancelOnError: true,
    );
  }

  @override
  void onReceiveData(Object data) {
    if (!_ready) return;
    switch (data) {
      case RecorderMessage.sync:
        _units = readSettings(_db).units;
        _sharer.reload();
        _news.reload();
        _recorder.sync();
      case RecorderMessage.full:
        _encoder.reset();
        _watchedUntil = _tick + _watchSeconds;
        _publish();
      case RecorderMessage.watch:
        _watchedUntil = _tick + _watchSeconds;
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
      _recorder.dispose();
      _db.close();
    }
    _client.close();
  }
}

String notificationText(TrackStats s, Units units) {
  final metric = units == Units.metric;
  final speed = (s.maxSpeed ?? 0) * (metric ? 3.6 : 2.236936);
  final distance = s.skiDistanceM / (metric ? 1000 : 1609.344);
  final down = s.descentM * (metric ? 1 : 3.28084);
  return [
    '${s.runCount} ${s.runCount == 1 ? 'run' : 'runs'}',
    '${distance.toStringAsFixed(1)} ${metric ? 'km' : 'mi'}',
    '${down.round()} ${metric ? 'm' : 'ft'} down',
    if (s.maxSpeed != null) 'max ${speed.round()} ${metric ? 'km/h' : 'mph'}',
  ].join(' · ');
}
