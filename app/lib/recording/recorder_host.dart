import 'package:flutter_foreground_task/flutter_foreground_task.dart';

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
        channelName: 'Recording',
        channelDescription: 'Shown while a ski day is being recorded',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: true,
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
      notificationTitle: paused ? 'Recording paused' : 'Recording, waiting for GPS',
      notificationText: 'Your ski day is saved as you go',
      notificationIcon: const NotificationIcon(
        metaDataName: 'io.github.johannwzk.skitogether.NOTIFICATION_ICON',
      ),
      notificationButtons: const [
        NotificationButton(id: RecorderTask.stopButton, text: 'Stop'),
      ],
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
