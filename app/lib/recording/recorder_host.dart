import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_foreground_task/models/service_options.dart';
import 'package:platform/platform.dart';

import '../ui/strings.dart';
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
    final options = _options(paused: paused);
    final result = await FlutterForegroundTask.startService(
      serviceId: options.serviceId,
      serviceTypes: options.serviceTypes,
      notificationTitle: options.notificationContentTitle,
      notificationText: options.notificationContentText,
      notificationIcon: options.notificationIcon,
      notificationButtons: options.notificationButtons,
      callback: options.callback,
    );
    return result is ServiceRequestSuccess || await running;
  }

  /// With which Android can start the recorder while the app is closed.
  Map<String, Object?> startArguments() => _options(paused: false).toJson(const LocalPlatform());

  ServiceStartOptions _options({required bool paused}) => ServiceStartOptions(
    serviceId: 7350,
    serviceTypes: [ForegroundServiceTypes.location],
    androidNotificationOptions: FlutterForegroundTask.androidNotificationOptions!,
    iosNotificationOptions: FlutterForegroundTask.iosNotificationOptions!,
    foregroundTaskOptions: FlutterForegroundTask.foregroundTaskOptions!,
    notificationContentTitle: paused ? S.noticePaused : S.noticeNoGps,
    notificationContentText: S.noticeStart,
    notificationIcon: const NotificationIcon(
      metaDataName: 'io.github.johannwzk.skitogether.NOTIFICATION_ICON',
    ),
    notificationButtons: [RecorderTask.button(paused: paused)],
    callback: recorderEntryPoint,
  );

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
