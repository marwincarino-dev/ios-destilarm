import CoreLocation
import XCTest

/// Takes the App Store screenshots. Run it on a 6.9-inch iPhone simulator.
@MainActor
final class StoreScreenshotTests: XCTestCase {
    private let station = CLLocation(latitude: 14.5492, longitude: 121.0280)
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws { continueAfterFailure = false }

    func testStoreScreenshots() throws {
        move(metersAway: 9_000)
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        pick("Greenbelt 5", from: app.buttons["Set Home"])
        app.buttons["confirm-alarm"].tap()
        XCTAssertTrue(app.switches["Home"].waitForExistence(timeout: 10))
        sleep(1)
        pick("SM Mall of Asia", from: app.buttons["Set Office"])
        app.buttons["confirm-alarm"].tap()
        XCTAssertTrue(app.switches["Office"].waitForExistence(timeout: 10))
        sleep(1)
        capture("1 Home")

        pick("Ayala Station", from: app.buttons["where-to"], captureAs: "2 Search")
        let byTime = app.switches["by-time"]
        if !byTime.isHittable { app.swipeUp() }
        byTime.switches.firstMatch.tap()
        sleep(2)
        let timeMenu = app.descendants(matching: .any)["time-before"]
        if timeMenu.exists && timeMenu.frame.maxY > app.buttons["confirm-alarm"].frame.minY {
            app.swipeUp()
            sleep(1)
        }
        capture("3 Set alarm")
        app.buttons["confirm-alarm"].tap()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        let card = app.buttons["trip-card"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        for step in 1...20 {
            move(metersAway: 9_000 - Double(step) * 24)
            sleep(2)
        }
        card.tap()
        sleep(4)
        capture("4 Trip")

        move(metersAway: 480)
        let stop = app.buttons["stop-alarm"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        sleep(8)
        capture("5 Ringing")
        stop.tap()
        sleep(1)
    }

    /// The picture App Review needs for the in-app purchase. It is not shown in the store.
    func testPurchaseScreenshot() {
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["add-place"].waitForExistence(timeout: 10))
        app.buttons["add-place"].tap()
        XCTAssertTrue(app.buttons["pro-buy"].waitForExistence(timeout: 10))
        sleep(2)
        capture("purchase review")
    }

    private func pick(_ text: String, from button: XCUIElement, captureAs name: String? = nil) {
        button.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        sleep(2)
        field.typeText(text)
        let suggestion = app.buttons["suggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20))
        sleep(2)
        if let name { capture(name) }
        suggestion.tap()
        XCTAssertTrue(app.buttons["confirm-alarm"].waitForExistence(timeout: 20))
        sleep(1)
    }

    private func move(metersAway: Double) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(
            latitude: station.coordinate.latitude - metersAway / 111_195, longitude: station.coordinate.longitude
        ))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
