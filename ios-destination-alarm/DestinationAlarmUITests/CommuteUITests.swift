import CoreLocation
import XCTest

/// Replays commutes on the simulator. Location access must be granted beforehand:
/// `xcrun simctl privacy <device> grant location mpsc.tripalarm`
@MainActor
final class CommuteUITests: XCTestCase {
    private let destination = CLLocationCoordinate2D(latitude: 14.5547, longitude: 121.0244)
    private var app: XCUIApplication!
    private var springboard: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    func testInstantAlarmRingsWhileAppIsInBackground() throws {
        try startAlarm(from: 3_000)
        capture("1 Home with trip")
        app.buttons["trip-card"].tap()
        XCTAssertTrue(app.buttons["Cancel Alarm"].waitForExistence(timeout: 5))
        capture("1b Trip")

        XCUIDevice.shared.press(.home)
        ride(from: 3_000, to: 900, metersPerSecond: 60)
        assertSilent()
        ride(from: 900, to: 420, metersPerSecond: 60)

        let rang = alarmAlert.waitForExistence(timeout: 20)
        capture("2 Ringing in background")
        XCTAssertTrue(rang, "The alarm was not shown")

        if isLegacy { sleep(4) } // Leaves time for the log to show the looping sound.
        app.activate()
        let stop = app.buttons["stop-alarm"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        capture("3 Ringing in app")
        stop.tap()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["trip-card"].exists)
        capture("4 After stop")
    }

    /// At 60 m/s, five minutes before arrival is 18 km away. Up to 30 seconds early is accepted.
    func testTimeAlarmRingsAboutFiveMinutesBefore() throws {
        try startAlarm(from: 23_000, byTime: true)
        XCUIDevice.shared.press(.home)
        ride(from: 23_000, to: 19_800, metersPerSecond: 60)
        assertSilent()
        ride(from: 19_800, to: 17_000, metersPerSecond: 60)
        // Before iOS 26 the banner fades and comes back every 30 seconds.
        XCTAssertTrue(alarmAlert.waitForExistence(timeout: 35), "The alarm was not shown")
        capture("Time alarm")
    }

    /// No new position arrives after 2 km, as in a tunnel. The backup alarm has to ring by itself.
    func testBackupRingsWhenPositionsStop() throws {
        try startAlarm(from: 4_000)
        XCUIDevice.shared.press(.home)
        ride(from: 4_000, to: 2_000, metersPerSecond: 60)
        assertSilent()
        XCTAssertTrue(alarmAlert.waitForExistence(timeout: 120), "The backup did not ring")
        capture("Backup alarm")
    }

    func testWidgetLinksReplaceTheOpenScreen() throws {
        app.launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Test Alarm"].waitForExistence(timeout: 5) || app.switches["By time"].exists)
        app.open(URL(string: "tripalarm://new")!)
        XCTAssertTrue(app.buttons["Choose on map"].waitForExistence(timeout: 5))
        app.open(URL(string: "tripalarm://trip")!)
        XCTAssertTrue(app.staticTexts["No active alarm"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 5))
    }

    func testTooCloseIsRefusedAndCancelWorks() throws {
        try startAlarm(from: 200, expectsTrip: false)
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS 'already'")
        ).firstMatch.waitForExistence(timeout: 15))
        capture("Too close")

        move(to: 3_000)
        sleep(16) // The one-off position is reused for 15 seconds.
        app.buttons["confirm-alarm"].tap()
        allowAlarmsIfAsked()
        XCTAssertTrue(app.buttons["trip-card"].waitForExistence(timeout: 20))
        app.buttons["trip-card"].tap()
        app.buttons["Cancel Alarm"].tap()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
    }

    // MARK: Steps

    private var isLegacy: Bool {
        if #available(iOS 26.0, *) { false } else { true }
    }

    private var alarmAlert: XCUIElement {
        springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Almost there'")
        ).firstMatch
    }

    /// Picks the place by opening the map while standing on it, then moves away before starting.
    private func startAlarm(from metersAway: Double, byTime: Bool = false, expectsTrip: Bool = true) throws {
        XCUIDevice.shared.location = XCUILocation(location: location(0))
        app.launch()
        app.buttons["where-to"].tap()
        sleep(2) // Let the keyboard finish appearing.
        app.buttons["Choose on map"].tap()
        let use = app.buttons["Use This Place"]
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        XCTAssertTrue(use.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        sleep(2)
        use.tap()
        let start = app.buttons["confirm-alarm"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        if byTime {
            setSwitch("By distance", identifier: "by-distance", on: false)
        } else {
            setSwitch("By distance", identifier: "by-distance", on: true)
            setSwitch("By time", identifier: "by-time", on: false)
        }
        capture("Set alarm")
        move(to: metersAway)
        sleep(16)
        start.tap()
        allowAlarmsIfAsked()
        if expectsTrip {
            XCTAssertTrue(app.buttons["trip-card"].waitForExistence(timeout: 20))
            assertSilent()
        }
    }

    private func setSwitch(_ label: String, identifier: String, on: Bool) {
        let toggle = app.switches[identifier].exists ? app.switches[identifier] : app.switches[label]
        if !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let isOn = toggle.value as? String == "1"
        if isOn != on { toggle.switches.firstMatch.tap() }
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0")
    }

    private func allowAlarmsIfAsked() {
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    private func assertSilent() {
        guard alarmAlert.exists else { return }
        capture("Rang too early")
        XCTFail("Rang too early")
    }

    private func ride(from start: Double, to end: Double, metersPerSecond: Double) {
        var distance = start
        while distance > end {
            distance = max(end, distance - metersPerSecond * 2)
            move(to: distance)
            sleep(2)
        }
    }

    private func move(to metersAway: Double) {
        XCUIDevice.shared.location = XCUILocation(location: location(metersAway))
    }

    private func location(_ metersAway: Double) -> CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(
                latitude: destination.latitude - metersAway / 111_195,
                longitude: destination.longitude
            ),
            altitude: 10, horizontalAccuracy: 10, verticalAccuracy: 10, timestamp: .now
        )
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
