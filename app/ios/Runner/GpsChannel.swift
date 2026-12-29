import CoreLocation
import Flutter

/// Sends the fixes of the phone to Dart, about once a second, like GpsChannel.kt.
///
/// Location updates are also what keeps the app awake in the background. So they run
/// as long as the recorder does, roughly while it does not listen: a break would
/// otherwise end with a sleeping app that does not notice that the skier goes on.
final class GpsChannel: NSObject, FlutterStreamHandler, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var events: FlutterEventSink?

  init(_ messenger: FlutterBinaryMessenger) {
    super.init()
    manager.delegate = self
    manager.activityType = .otherNavigation
    // iOS may put an app to sleep that asks for less than this or filters by distance.
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    manager.pausesLocationUpdatesAutomatically = false
    manager.allowsBackgroundLocationUpdates = true
    manager.showsBackgroundLocationIndicator = true
    manager.startUpdatingLocation()
    FlutterEventChannel(name: "skitogether/gps", binaryMessenger: messenger).setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
    events = eventSink
    manager.desiredAccuracy = kCLLocationAccuracyBest
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    events = nil
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    return nil
  }

  func stop() {
    events = nil
    manager.stopUpdatingLocation()
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let events else { return }
    for location in locations {
      // The first one is often a remembered one.
      guard location.horizontalAccuracy >= 0, location.timestamp.timeIntervalSinceNow > -10 else {
        continue
      }
      var fix: [String: Any] = [
        "t": Int(location.timestamp.timeIntervalSince1970 * 1000),
        "lat": location.coordinate.latitude,
        "lon": location.coordinate.longitude,
        "acc": location.horizontalAccuracy,
      ]
      // Above the sea already, unlike Android's.
      if location.verticalAccuracy > 0 { fix["ele"] = location.altitude }
      if location.speed >= 0 { fix["v"] = location.speed }
      events(fix)
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    // Anything else passes: iOS keeps trying.
    guard (error as? CLError)?.code == .denied else { return }
    events?(FlutterError(code: "gps", message: error.localizedDescription, details: nil))
  }
}
