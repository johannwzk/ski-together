import XCTest

/// Uses the app in the simulator like a person would. `tour.py` starts it, runs the
/// server with two friends, moves the simulator and gives the values below.
final class Tour: XCTestCase {
    private let given = ProcessInfo.processInfo.environment
    private let app = XCUIApplication(bundleIdentifier: "io.github.johannwzk.skitogether")
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private struct Thing {
        let words: String
        let frame: CGRect
        let isField: Bool
    }

    override func setUp() {
        continueAfterFailure = true
    }

    func testADayWithFriends() throws {
        XCUIDevice.shared.appearance = .light
        app.launch()
        find("With friends", 60)
        shoot("01-first-open")

        XCUIDevice.shared.system.open(URL(string: given["LINK"]!)!)
        answerSystem(["Open"], 5)
        find("Join .Ski day", 30)
        shoot("02-join")
        if let field = look(app).first(where: \.isField) {
            tap(field)
            app.typeText("Alex\n")
        }
        tap("^Join$")
        find("Get ready|Start")
        sleep(5)
        shoot("03-joined")

        for i in 0..<16 {
            if hit("Pause") != nil { break }
            shoot(String(format: "05-getting-ready-%02d", i))
            if answerSystem(["Allow While Using App", "Change to Always Allow", "Allow", "OK"], 1) { continue }
            if let button = hit("^Allow$") ?? hit("^Start$") { tap(button) } else { sleep(2) }
        }
        find("Pause", 20)
        sleep(45)
        shoot("10-riding-up")
        app.swipeUp()
        shoot("11-friends")
        tap("Lena")
        sleep(3)
        shoot("12-watching-lena")
        tap("My day")
        shoot("13-my-day")

        // A minute with the phone in the pocket.
        XCUIDevice.shared.press(.home)
        sleep(4)
        shoot("20-in-the-pocket")
        sleep(60)
        app.activate()
        sleep(3)
        shoot("21-out-of-the-pocket")

        tap("Together")
        sleep(3)
        XCUIDevice.shared.appearance = .dark
        sleep(4)
        shoot("16-dark")
        tap("My day")
        shoot("17-my-day-dark")
        XCUIDevice.shared.appearance = .light
        sleep(90)
        shoot("18-my-day-later")

        // iOS ends the app while it records. It may start it again after some way.
        app.terminate()
        sleep(3)
        shoot("30-ended")
        var back = false
        for i in 0..<18 where !back {
            sleep(10)
            back = app.state != .notRunning
            print("TOUR after \(i * 10 + 13) s the app is in state \(app.state.rawValue)")
        }
        print("TOUR iOS started the ended app again: \(back)")
        shoot("31-some-way-later")
        app.activate()
        find("Pause|Continue|Start", 30)
        shoot("32-opened-again")

        tap("My day")
        tap("^Stop$")
        shoot("40-stop")
        tap("End and save", 8)
        sleep(3)
        tap("History")
        shoot("41-history")
    }

    // MARK: - Eyes and fingers

    private func look(_ who: XCUIApplication) -> [Thing] {
        guard let all = try? who.snapshot() else { return [] }
        var things: [Thing] = []
        func walk(_ one: XCUIElementSnapshot) {
            let words = [one.label, one.value as? String, one.placeholderValue].compactMap { $0 }
                .filter { !$0.isEmpty }.joined(separator: " ")
            let isField = one.elementType == .textField || one.elementType == .textView
            if (!words.isEmpty || isField) && !one.frame.isEmpty {
                things.append(Thing(words: words, frame: one.frame, isField: isField))
            }
            one.children.forEach(walk)
        }
        walk(all)
        return things
    }

    /// The innermost match: buttons lie inside panels that repeat their text.
    private func hit(_ pattern: String) -> Thing? {
        look(app).filter { $0.words.range(of: pattern, options: .regularExpression) != nil }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    @discardableResult
    private func find(_ pattern: String, _ seconds: Double = 25) -> Thing? {
        let end = Date().addingTimeInterval(seconds)
        while true {
            if let thing = hit(pattern) { return thing }
            if Date() > end { break }
            if !answerSystem(["Allow While Using App", "Allow", "OK"], 0) { usleep(500_000) }
        }
        print("TOUR on screen:", look(app).map(\.words))
        shoot("missing-\(pattern.filter(\.isLetter))")
        XCTFail("not found: \(pattern)")
        return nil
    }

    private func tap(_ thing: Thing) {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: thing.frame.midX, dy: thing.frame.midY)).tap()
        usleep(1_500_000)
    }

    private func tap(_ pattern: String, _ seconds: Double = 25) {
        if let thing = find(pattern, seconds) { tap(thing) }
    }

    /// Taps one of the buttons of a question by iOS itself.
    @discardableResult
    private func answerSystem(_ buttons: [String], _ seconds: Double) -> Bool {
        let alert = system.alerts.firstMatch
        guard alert.waitForExistence(timeout: seconds) else { return false }
        shoot("system-\(alert.label.filter(\.isLetter).prefix(40))")
        for name in buttons where alert.buttons[name].exists {
            alert.buttons[name].tap()
            sleep(1)
            return true
        }
        print("TOUR unknown question:", alert.label, alert.buttons.allElementsBoundByIndex.map(\.label))
        return false
    }

    private func shoot(_ name: String) {
        sleep(1)
        let picture = XCUIScreen.main.screenshot().pngRepresentation
        try? picture.write(to: URL(fileURLWithPath: "\(given["PICTURES"]!)/\(name).png"))
        print("TOUR picture", name)
    }
}
