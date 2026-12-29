import Flutter
import flutter_foreground_task

/// Gives the engine that records its GPS and its notices. It lives in the app's own
/// process: iOS has no service that could go on without the app.
final class RecorderEngine: FlutterForegroundTaskLifecycleListener {
  static let shared = RecorderEngine()

  private var gps: GpsChannel?

  func onEngineCreate(flutterEngine: FlutterEngine?) {
    guard let messenger = flutterEngine?.binaryMessenger else { return }
    gps = GpsChannel(messenger)
    Notices.shared.connect(messenger)
    Notices.shared.watchRecording()
    Resume.shared.recordingStarted()
  }

  func onEngineWillDestroy() {
    gps?.stop()
    gps = nil
    // Written by the plugin before it ends the recorder. A recording that ends with
    // the app is still open, so iOS may start the app again for it.
    if UserDefaults.standard.string(forKey: "backgroundServiceAction") == "APP_TERMINATE" {
      Notices.shared.interrupted()
    } else {
      Notices.shared.recordingEnded()
      Resume.shared.recordingEnded()
    }
  }

  func onTaskStart(starter: FlutterForegroundTaskStarter) {}
  func onTaskRepeatEvent() {}
  func onTaskDestroy() {}
}
