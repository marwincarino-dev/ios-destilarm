import CoreLocation
import XCTest

/// Time is the default wake-up. Distance is a second choice from a short list.
@MainActor
final class TriggerControlsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    func testDistanceChoicesAndTimeMenu() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 14.5547, longitude: 121.0244))
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        app.buttons["where-to"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        sleep(2)
        field.typeText("Ayala Station")
        let suggestion = app.buttons["suggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20))
        suggestion.tap()
        XCTAssertTrue(app.buttons["confirm-alarm"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Choose on map"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Move Pin"].exists)
        XCTAssertFalse(app.buttons["Choose from map"].exists)

        let byTime = app.switches["by-time"]
        XCTAssertTrue(byTime.waitForExistence(timeout: 5))
        XCTAssertEqual(byTime.value as? String, "1")
        let menu = app.buttons["time-before"].exists ? app.buttons["time-before"] : app.descendants(matching: .any)["time-before"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        XCTAssertTrue(app.buttons["5 min"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["10 min"].exists)
        XCTAssertFalse(app.buttons["1 min"].exists)
        let hour = app.buttons["1 hr"].firstMatch
        XCTAssertTrue(hour.waitForExistence(timeout: 3))
        hour.tap()
        sleep(1)
        capture("Time choices")

        XCTAssertFalse(app.sliders["distance-slider"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["distance-choice"].exists)
        let byDistance = app.switches["by-distance"].exists ? app.switches["by-distance"] : app.switches["By distance"]
        if !byDistance.isHittable { app.swipeUp() }
        byDistance.switches.firstMatch.tap()
        let choice = app.buttons["distance-choice"].exists ? app.buttons["distance-choice"] : app.descendants(matching: .any)["distance-choice"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        let kilometre = app.buttons["1 km"].firstMatch
        XCTAssertTrue(kilometre.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["50 m"].exists || app.staticTexts["50 m"].exists)
        XCTAssertTrue(app.buttons["100 m"].exists || app.staticTexts["100 m"].exists)
        XCTAssertTrue(app.buttons["300 m"].exists || app.staticTexts["300 m"].exists)
        XCTAssertTrue(app.buttons["3 km"].exists || app.staticTexts["3 km"].exists)
        kilometre.tap()
        sleep(1)
        capture("Distance choices")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
