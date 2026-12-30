import CoreLocation
import XCTest

/// Visits every screen and keeps a screenshot of each.
/// `TOUR_ARGS` adds launch arguments, for example a language or text size.
@MainActor
final class ScreenTourUITests: XCTestCase {
    private let office = CLLocation(latitude: 14.5547, longitude: 121.0244)
    private let away = CLLocation(latitude: 14.5147, longitude: 121.0244)
    private let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    func testEveryScreen() throws {
        let extra = ProcessInfo.processInfo.environment["TOUR_ARGS"] ?? ""
        XCUIDevice.shared.location = XCUILocation(location: office)
        app.launchArguments = ["-uiTesting", "-proUnlocked"] + extra.split(separator: " ").map(String.init)
        app.launch()
        let whereTo = app.buttons["where-to"]
        XCTAssertTrue(whereTo.waitForExistence(timeout: 10))
        capture("1 Home empty")

        // Search with real text and save the result as an instant alarm that is also kept.
        whereTo.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        sleep(2)
        field.typeText("Ayala Station")
        let suggestion = app.buttons["suggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20))
        sleep(1)
        capture("2 Search")
        suggestion.tap()
        XCTAssertTrue(app.buttons["confirm-alarm"].waitForExistence(timeout: 20))
        sleep(2)
        app.switches["save-place"].switches.firstMatch.tap()
        sleep(1)
        capture("3 Set alarm")

        // Start from further away.
        XCUIDevice.shared.location = XCUILocation(location: away)
        sleep(2)
        app.buttons["confirm-alarm"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        let card = app.buttons["trip-card"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        sleep(2)
        capture("4 Home active")
        card.tap()
        XCTAssertTrue(app.staticTexts["trip-distance"].firstMatch.waitForExistence(timeout: 10) || app.scrollViews.firstMatch.exists)
        sleep(3)
        capture("5 Trip")
        app.buttons["cancel-alarm"].tap()
        XCTAssertTrue(whereTo.waitForExistence(timeout: 10))
        XCTAssertFalse(card.exists)

        // The place was kept. Add a time to it.
        app.buttons["saved-alarm"].firstMatch.tap()
        let byTime = app.switches["by-time"]
        XCTAssertTrue(byTime.waitForExistence(timeout: 10))
        sleep(1)
        byTime.switches.firstMatch.tap()
        sleep(1)
        capture("7 Edit alarm")
        app.buttons["confirm-alarm"].tap()
        XCTAssertTrue(whereTo.waitForExistence(timeout: 10))
        sleep(2)
        capture("8 Home saved")

        app.buttons["settings"].tap()
        sleep(2)
        capture("6 Settings")
        app.swipeUp()
        XCTAssertTrue(app.buttons["test-alarm"].waitForExistence(timeout: 10))
        app.buttons["test-alarm"].tap()
        sleep(9)
        capture("9 Test alarm")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
