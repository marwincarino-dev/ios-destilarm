import CoreLocation
import XCTest

/// Adds the medium widget to the Home Screen and starts a saved alarm from it.
/// Uses the real alarm store, because the widget cannot see an in-memory one.
@MainActor
final class WidgetUITests: XCTestCase {
    private let home = CLLocation(latitude: 14.5547, longitude: 121.0244)
    private let away = CLLocation(latitude: 14.5147, longitude: 121.0244)
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws { continueAfterFailure = false }

    func testStartAndCancelFromWidget() throws {
        let app = XCUIApplication()
        try saveHomeIfNeeded(app)
        XCUIDevice.shared.location = XCUILocation(location: away)
        XCUIDevice.shared.press(.home)
        sleep(2)
        addWidgetIfNeeded()
        capture("Widget off")

        tapHomeSwitch()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        sleep(6)
        capture("After widget start")
        app.activate()
        XCTAssertTrue(app.buttons["trip-card"].waitForExistence(timeout: 15))

        XCUIDevice.shared.press(.home)
        sleep(3)
        capture("Widget on")
        tapHomeSwitch()
        sleep(4)
        capture("Widget cancelled")
        XCTAssertNotEqual(app.state, .runningForeground, "Cancelling should not open the app")
        app.activate()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["trip-card"].exists)
    }

    func testLockedWidgetOpensPro() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-proLocked"]
        app.launch()
        finishOnboardingIfNeeded(app)
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        sleep(2)
        addWidgetIfNeeded()
        sleep(2)
        capture("Widget locked")
        if #available(iOS 26.0, *) { XCTAssertFalse(springboard.switches["Home"].exists) }
        widget.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        XCTAssertTrue(app.buttons["pro-buy"].waitForExistence(timeout: 15))
        capture("Pro from widget")
        app.buttons["pro-buy"].tap()
        XCTAssertTrue(app.buttons["pro-done"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        sleep(3)
        capture("Widget unlocked")
        if #available(iOS 26.0, *) { XCTAssertFalse(springboard.staticTexts["Unlock with Pro"].exists) }
    }

    /// Starts from the widget with the app fully quit, then travels to the stop.
    /// The relaunched app finds no purchase, as after a refund, and must ring all the same.
    func testRingsWhenStartedFromWidget() throws {
        let app = XCUIApplication()
        try saveHomeIfNeeded(app)
        XCUIDevice.shared.location = XCUILocation(location: away)
        XCUIDevice.shared.press(.home)
        sleep(2)
        addWidgetIfNeeded()
        app.terminate()
        sleep(2)

        tapHomeSwitch()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 8) { allow.tap() }
        sleep(12)
        capture("Started from quit")
        XCUIDevice.shared.press(.home)
        for step in 1...8 {
            let latitude = away.coordinate.latitude + (home.coordinate.latitude - away.coordinate.latitude) * Double(step) / 8
            XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: latitude, longitude: 121.0244))
            sleep(3)
        }
        capture("Arrived from widget")
        let alert = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Almost there'")).firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 35))
        app.activate()
        let stop = app.buttons["stop-alarm"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["trip-card"].exists)
    }

    private func saveHomeIfNeeded(_ app: XCUIApplication) throws {
        XCUIDevice.shared.location = XCUILocation(location: home)
        app.launchArguments = ["-proUnlocked"]
        app.launch()
        finishOnboardingIfNeeded(app)
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        guard app.buttons["Set Home"].exists else { return }
        app.buttons["Set Home"].tap()
        sleep(2)
        app.buttons["Choose on map"].tap()
        let use = app.buttons["Use This Place"]
        XCTAssertTrue(use.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        sleep(2)
        use.tap()
        XCTAssertTrue(app.buttons["confirm-alarm"].waitForExistence(timeout: 10))
        app.buttons["confirm-alarm"].tap()
        XCTAssertTrue(app.switches["Home"].waitForExistence(timeout: 10))
        capture("Saved home")
    }

    private var widget: XCUIElement {
        springboard.icons.matching(NSPredicate(format: "label == 'TripAlarm' AND value == 'Widget'")).firstMatch
    }

    /// Before iOS 26, tests cannot see inside a widget, so this taps where the switch is drawn.
    private func tapHomeSwitch() {
        if #available(iOS 26.0, *) {
            let toggle = springboard.switches["Home"].firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 10))
            toggle.tap()
        } else {
            XCTAssertTrue(widget.waitForExistence(timeout: 10))
            widget.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.17)).tap()
        }
    }

    private func addWidgetIfNeeded() {
        if widget.waitForExistence(timeout: 3) { return }
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68)).press(forDuration: 2)
        springboard.buttons["Edit"].firstMatch.tap()
        springboard.buttons["Add Widget"].firstMatch.tap()
        let search = springboard.searchFields
            .matching(NSPredicate(format: "identifier != 'dewey-search-field'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("TripAlarm")
        sleep(2)
        capture("Widget search")
        search.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 2.8)).tap()
        sleep(2)
        capture("Widget gallery small")
        springboard.swipeLeft()
        sleep(1)
        capture("Widget gallery")
        springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch.tap()
        sleep(2)
        if springboard.buttons["Done"].exists { springboard.buttons["Done"].tap() }
        sleep(2)
    }

    private func finishOnboardingIfNeeded(_ app: XCUIApplication) {
        let start = app.buttons["get-started"]
        if start.waitForExistence(timeout: 2) { start.tap() }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
