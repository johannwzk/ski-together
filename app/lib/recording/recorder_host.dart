import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../data/database.dart';
import '../ui/strings.dart';
import 'recorder.dart';
import 'recorder_service.dart';

/// Access to the background service that records; replaced in tests.
abstract class RecorderHost {
  Future<bool> get running;

  /// Returns false when the system refused.
  Future<bool> start({required bool paused});
  Future<void> restart();
  Future<void> stop();
  void send(String message);
  void listen(void Function(Object message) onMessage);
}

class ForegroundServiceHost implements RecorderHost {
  ForegroundServiceHost() {
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'recording',
        channelName: S.noticeChannel,
        channelDescription: S.noticeChannelText,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowAutoRestart: true,
        allowWakeLock: true,
        stopWithTask: false,
      ),
    );
  }

  @override
  Future<bool> get running => FlutterForegroundTask.isRunningService;

  @override
  Future<bool> start({required bool paused}) async {
    final result = await FlutterForegroundTask.startService(
      serviceId: 7350,
      serviceTypes: [ForegroundServiceTypes.location],
      notificationTitle: paused ? S.noticePaused : S.noticeNoGps,
      notificationText: S.noticeStart,
      notificationIcon: const NotificationIcon(
        metaDataName: 'io.github.johannwzk.skitogether.NOTIFICATION_ICON',
      ),
      notificationButtons: [RecorderTask.button(paused: paused)],
      callback: recorderEntryPoint,
    );
    return result is ServiceRequestSuccess || await running;
  }

  @override
  Future<void> restart() => FlutterForegroundTask.restartService();

  @override
  Future<void> stop() => FlutterForegroundTask.stopService();

  @override
  void send(String message) => FlutterForegroundTask.sendDataToTask(message);

  @override
  void listen(void Function(Object message) onMessage) =>
      FlutterForegroundTask.addTaskDataCallback(onMessage);
}

/// iOS ended the app during a recording and started it again in the background,
/// without a screen and without `main` (`Resume.swift`).
@pragma('vm:entry-point')
Future<void> resumeRecording() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDb.open(await AppDb.defaultPath());
  try {
    await goOnRecording(db, ForegroundServiceHost(), DateTime.now().toUtc());
  } finally {
    db.close();
    await const MethodChannel('skitogether/resume').invokeMethod<void>('done');
  }
}

/// Starts the recorder for a session that is still open, unless that was long ago.
Future<void> goOnRecording(AppDb db, RecorderHost host, DateTime now) async {
  final open = db.openSession();
  if (open == null || await host.running) return;
  if (Recorder.isStale(db, open, now)) {
    db.finishSession(open.key);
  } else {
    await host.start(paused: open.state == SessionState.paused);
  }
}
