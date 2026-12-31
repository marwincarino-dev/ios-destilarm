import CoreLocation
import XCTest

/// Distance starts as a slider. Custom switches it to round choices. Time uses a short menu.
@MainActor
final class TriggerControlsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    func testSliderCustomChoicesAndTimeMenu() throws {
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

        let slider = app.sliders["distance-slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["distance-choice"].exists)
        slider.adjust(toNormalizedSliderPosition: 1)
        sleep(1)
        XCTAssertTrue(app.staticTexts["3 km"].waitForExistence(timeout: 3) || slider.value as? String == "3 km")

        let custom = app.buttons["custom-distance"]
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.tap()
        sleep(1)
        XCTAssertFalse(app.sliders["distance-slider"].exists)
        let choice = app.buttons["distance-choice"].exists ? app.buttons["distance-choice"] : app.descendants(matching: .any)["distance-choice"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        let shortest = app.buttons["100 m"].firstMatch
        XCTAssertTrue(shortest.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["1 km"].exists || app.staticTexts["1 km"].exists)
        shortest.tap()
        sleep(1)
        capture("Custom distance")

        app.buttons["custom-distance"].tap()
        XCTAssertTrue(app.sliders["distance-slider"].waitForExistence(timeout: 5))

        let byTime = app.switches["by-time"]
        if !byTime.isHittable { app.swipeUp() }
        byTime.switches.firstMatch.tap()
        let menu = app.buttons["time-before"].exists ? app.buttons["time-before"] : app.descendants(matching: .any)["time-before"]
        if !menu.waitForExistence(timeout: 5) { app.swipeUp() }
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
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
