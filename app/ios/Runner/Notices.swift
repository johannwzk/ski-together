import Flutter
import UserNotifications
import app_links

/// The notifications of the recorder, like RecorderNotices.kt.
final class Notices: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Notices()

  private static let paused = "paused"
  private static let meet = "meet"
  private static let stopped = "interrupted"
  private static let goOn = "continue"

  /// How long after the last sign of life one is told that recording stopped.
  private static let silence: TimeInterval = 10 * 60

  private let center = UNUserNotificationCenter.current()
  private var channel: FlutterMethodChannel?
  private var watch: Timer?

  func start() {
    center.delegate = self
  }

  func connect(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "skitogether/notices", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      let texts = call.arguments as? [String: String] ?? [:]
      switch call.method {
      case "stillPaused":
        self.show(Self.paused, texts["title"] ?? "Still paused. Continue recording?",
          texts["text"] ?? "You are on the move again.", button: texts["button"] ?? "Continue")
      case "saved":
        self.show("saved", texts["title"] ?? "Your day was saved",
          texts["text"] ?? "Recording ended by itself.", loud: false)
      case "meet", "meetCancelled":
        self.show(Self.meet, texts["title"] ?? "", texts["text"] ?? "", loud: call.method == "meet")
      case "clearMeet":
        self.clear(Self.meet)
      case "clearPaused":
        self.clear(Self.paused)
      default:
        return result(FlutterMethodNotImplemented)
      }
      result(nil)
    }
    self.channel = channel
  }

  // --------------------------------------------------------- interrupted recording

  /// Nobody can tell when iOS ends the app without a word. So a notice waits all the
  /// time and is put off again and again while the recorder runs.
  func watchRecording() {
    putOff()
    watch?.invalidate()
    watch = Timer.scheduledTimer(withTimeInterval: Self.silence / 3, repeats: true) { [weak self] _ in
      self?.putOff()
    }
  }

  func recordingEnded() {
    watch?.invalidate()
    watch = nil
    clear(Self.stopped)
  }

  /// The app is ending, for example because it was swiped away.
  func interrupted() {
    watch?.invalidate()
    watch = nil
    putOff(by: 5)
  }

  private func putOff(by seconds: TimeInterval = silence) {
    clear(Self.stopped)
    show(Self.stopped, "Recording was interrupted", "Tap to continue your day.", after: seconds)
  }

  // ------------------------------------------------------------------------- system

  private func show(
    _ id: String, _ title: String, _ text: String,
    loud: Bool = true, button: String? = nil, after seconds: TimeInterval? = nil
  ) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = text
    content.sound = loud ? .default : nil
    content.interruptionLevel = loud ? .active : .passive
    if let button {
      content.categoryIdentifier = id
      center.setNotificationCategories([
        UNNotificationCategory(
          identifier: id, actions: [UNNotificationAction(identifier: Self.goOn, title: button)],
          intentIdentifiers: [])
      ])
    }
    let trigger = seconds.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
    center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
  }

  private func clear(_ id: String) {
    center.removePendingNotificationRequests(withIdentifiers: [id])
    center.removeDeliveredNotifications(withIdentifiers: [id])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    done([.banner, .list, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler done: @escaping () -> Void
  ) {
    if response.actionIdentifier == Self.goOn {
      channel?.invokeMethod(Self.goOn, arguments: nil)
    } else if response.notification.request.identifier == Self.meet {
      AppLinks.shared.handleLink(url: URL(string: "skitogether://meet")!)
    }
    done()
  }
}
