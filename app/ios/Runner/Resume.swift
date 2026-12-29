import CoreLocation
import Flutter
import UIKit

/// Goes on with a recording after iOS ended the app, as RecorderGuard.kt does.
///
/// iOS starts an ended app again in the background once the phone has moved some
/// hundred metres, if location is allowed "always". No screen opens then and the
/// app's main() does not run, so a small entry point in Dart starts the recorder.
final class Resume: NSObject, CLLocationManagerDelegate {
  static let shared = Resume()

  private static let recording = "skitogether.recording"

  private let manager = CLLocationManager()
  private var engine: FlutterEngine?

  func recordingStarted() {
    UserDefaults.standard.set(true, forKey: Self.recording)
    wakeOnMoves()
  }

  func recordingEnded() {
    UserDefaults.standard.removeObject(forKey: Self.recording)
    manager.stopMonitoringSignificantLocationChanges()
  }

  func appStarted() {
    guard UserDefaults.standard.bool(forKey: Self.recording) else { return }
    wakeOnMoves()
    // With a screen the app itself looks for an interrupted recording.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
      if UIApplication.shared.connectedScenes.isEmpty { resume() }
    }
  }

  private func wakeOnMoves() {
    manager.delegate = self
    // Changing over to "always" while recording must count too.
    if manager.authorizationStatus == .authorizedAlways {
      manager.startMonitoringSignificantLocationChanges()
    }
  }

  private func resume() {
    guard engine == nil else { return }
    let engine = FlutterEngine(name: "resume", project: nil, allowHeadlessExecution: true)
    guard engine.run(
      withEntrypoint: "resumeRecording",
      libraryURI: "package:skitogether/recording/recorder_host.dart")
    else { return }
    GeneratedPluginRegistrant.register(with: engine)
    FlutterMethodChannel(name: "skitogether/resume", binaryMessenger: engine.binaryMessenger)
      .setMethodCallHandler { [weak self] _, result in
        result(nil)
        // Not within its own call.
        DispatchQueue.main.async {
          self?.engine?.destroyContext()
          self?.engine = nil
        }
      }
    self.engine = engine
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if UserDefaults.standard.bool(forKey: Self.recording) { wakeOnMoves() }
  }

  // Being started is all it is for.
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
