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

        // The map opens on the user's location, and the button brings it back after a drag.
        whereTo.tap()
        XCTAssertTrue(app.buttons["Choose on map"].waitForExistence(timeout: 5))
        sleep(2)
        app.buttons["Choose on map"].tap()
        let mapUse = app.buttons["Use This Place"]
        XCTAssertTrue(mapUse.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        XCTAssertTrue(app.buttons["recenter"].waitForExistence(timeout: 5))
        sleep(2)
        capture("1b Map")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.55)))
        sleep(2)
        capture("1c Map moved")
        app.buttons["recenter"].tap()
        XCTAssertTrue(mapUse.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        sleep(2)
        capture("1d Recentered")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Choose on map"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(whereTo.waitForExistence(timeout: 5))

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
        XCTAssertTrue(app.buttons["move-pin"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["move-pin"].label, "Choose on map")
        sleep(2)

        // Correct the pin, then carry on with the same place.
        app.buttons["move-pin"].tap()
        XCTAssertTrue(app.navigationBars["Choose on map"].waitForExistence(timeout: 10))
        let use = app.buttons["Use This Place"]
        XCTAssertTrue(use.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        XCTAssertTrue(app.buttons["recenter"].waitForExistence(timeout: 5))
        sleep(2)
        capture("3a Move pin")
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        middle.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.46)))
        sleep(2)
        XCTAssertTrue(use.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        capture("3b Pin moved")
        use.tap()
        XCTAssertTrue(app.buttons["confirm-alarm"].waitForExistence(timeout: 10))
        let timeChoice = app.descendants(matching: .any)["time-before"]
        for _ in 0..<4 where !timeChoice.exists {
            app.swipeUp()
            sleep(1)
        }
        XCTAssertTrue(timeChoice.waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["by-time"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["distance-choice"].exists)
        sleep(2)
        capture("3c After moving")

        let save = app.switches["save-place"]
        let start = app.buttons["confirm-alarm"]
        for _ in 0..<3 where !save.isHittable || save.frame.maxY > start.frame.minY - 8 {
            app.swipeUp()
            sleep(1)
        }
        save.switches.firstMatch.tap()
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

        // The place was kept. Add a distance to it.
        app.buttons["saved-alarm"].firstMatch.tap()
        sleep(2)
        let byDistance = app.switches["by-distance"].exists ? app.switches["by-distance"] : app.switches["By distance"]
        let confirm = app.buttons["confirm-alarm"]
        for _ in 0..<4 {
            if byDistance.exists && byDistance.frame.maxY < confirm.frame.minY - 4 { break }
            app.swipeUp()
            sleep(1)
        }
        XCTAssertTrue(byDistance.waitForExistence(timeout: 10))
        XCTAssertLessThan(byDistance.frame.maxY, confirm.frame.minY)
        sleep(1)
        byDistance.switches.firstMatch.tap()
        sleep(1)
        if byDistance.value as? String != "1" {
            byDistance.tap()
            sleep(1)
        }
        XCTAssertEqual(byDistance.value as? String, "1")
        capture("7 Edit alarm")
        app.buttons["confirm-alarm"].tap()
        XCTAssertTrue(whereTo.waitForExistence(timeout: 10))
        sleep(2)
        capture("8 Home saved")

        app.buttons["settings"].tap()
        sleep(2)
        capture("6 Settings")
        for _ in 0..<4 where !app.buttons["test-alarm"].exists {
            app.swipeUp()
            sleep(1)
        }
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
