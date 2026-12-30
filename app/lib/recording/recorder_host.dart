import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_foreground_task/models/service_options.dart';
import 'package:platform/platform.dart';

import '../ui/strings.dart';
import 'recorder_service.dart';

/// Access to the background service that records; replaced in tests.
abstract class RecorderHost {
  Future<bool> get running;

  /// With [onlyHelp] for my call for help while nothing is recorded. Returns false
  /// when the system refused.
  Future<bool> start({bool paused = false, bool onlyHelp = false});
  Future<void> restart();
  Future<void> stop();
  void send(String message);
  void listen(void Function(Object message) onMessage);
}

class ForegroundServiceHost implements RecorderHost {
  ForegroundServiceHost() {
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: _androidNotice,
      iosNotificationOptions: _iosNotice,
      foregroundTaskOptions: _task,
    );
  }

  AndroidNotificationOptions get _androidNotice => AndroidNotificationOptions(
    channelId: 'recordingShown',
    channelName: S.noticeChannel,
    channelDescription: S.noticeChannelText,
    // Android keeps notices of less importance off the lock screen. This one makes
    // no sound and does not vibrate either, which the plugin takes care of.
    channelImportance: NotificationChannelImportance.DEFAULT,
    onlyAlertOnce: true,
  );

  static const _iosNotice = IOSNotificationOptions(showNotification: false);

  static final _task = ForegroundTaskOptions(
    eventAction: ForegroundTaskEventAction.nothing(),
    autoRunOnBoot: true,
    autoRunOnMyPackageReplaced: true,
    allowAutoRestart: true,
    allowWakeLock: true,
    stopWithTask: false,
  );

  @override
  Future<bool> get running => FlutterForegroundTask.isRunningService;

  @override
  Future<bool> start({bool paused = false, bool onlyHelp = false}) async {
    final options = _options(paused: paused, onlyHelp: onlyHelp);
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
  Map<String, Object?> startArguments() => _options().toJson(Platform.current);

  ServiceStartOptions _options({bool paused = false, bool onlyHelp = false}) => ServiceStartOptions(
    serviceId: 7350,
    serviceTypes: [ForegroundServiceTypes.location],
    androidNotificationOptions: _androidNotice,
    iosNotificationOptions: _iosNotice,
    foregroundTaskOptions: _task,
    notificationContentTitle: onlyHelp
        ? S.noticeMyHelpNotSent
        : paused
        ? S.noticePaused
        : S.noticeNoGps,
    notificationContentText: onlyHelp ? S.noticeMyHelpNotSentText : S.noticeStart,
    notificationIcon: const NotificationIcon(
      metaDataName: 'io.github.johannwzk.skitogether.NOTIFICATION_ICON',
    ),
    notificationButtons: [if (!onlyHelp) RecorderTask.button(paused: paused)],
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
