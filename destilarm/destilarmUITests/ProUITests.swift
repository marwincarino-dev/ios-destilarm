import CoreLocation
import XCTest

/// Walks through every way to reach Pro, using a stand-in for the App Store.
/// `TOUR_ARGS` adds launch arguments, for example a language or text size.
@MainActor
final class ProUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 14.5547, longitude: 121.0244))
        let extra = ProcessInfo.processInfo.environment["TOUR_ARGS"] ?? ""
        app.launchArguments = ["-uiTesting"] + extra.split(separator: " ").map(String.init)
        app.launch()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
    }

    func testBuyFromHomeAndSettings() {
        capture("1 Home free")
        app.buttons["add-place"].tap()
        let buy = app.buttons["pro-buy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        sleep(1)
        capture("2 Pro")
        app.buttons["close-pro"].tap()
        XCTAssertTrue(buy.waitForNonExistence(timeout: 5))

        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["get-pro"].waitForExistence(timeout: 5))
        sleep(1)
        capture("3 Settings free")
        app.buttons["get-pro"].tap()
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        app.buttons["restore-purchase"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["pro-notice"].waitForExistence(timeout: 5))
        capture("4 Nothing to restore")
        buy.tap()
        XCTAssertTrue(app.buttons["pro-done"].waitForExistence(timeout: 5))
        sleep(1)
        capture("5 Unlocked")
        app.buttons["pro-done"].tap()

        XCTAssertTrue(app.buttons["pro-done"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["get-pro"].exists)
        sleep(1)
        capture("6 Settings Pro")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 5))
        sleep(1)
        capture("6b Home Pro")
        app.buttons["add-place"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5), "Pro must go straight to search")
    }

    func testBuyWhileSavingAnotherPlace() {
        app.buttons["where-to"].tap()
        sleep(2)
        app.buttons["Choose on map"].tap()
        let use = app.buttons["Use This Place"]
        XCTAssertTrue(use.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        sleep(2)
        use.tap()
        let confirm = app.buttons["confirm-alarm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        app.switches["save-place"].switches.firstMatch.tap()
        chooseOther()
        XCTAssertTrue(app.buttons["pro-buy"].waitForExistence(timeout: 10))
        sleep(1)
        capture("7 Pro in alarm sheet")

        // Going back keeps the alarm exactly as it was.
        app.navigationBars["TripAlarm Pro"].buttons.firstMatch.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(confirm.isEnabled)
        capture("8 Back without buying")

        chooseOther()
        XCTAssertTrue(app.buttons["pro-buy"].waitForExistence(timeout: 10))
        app.buttons["pro-buy"].tap()
        XCTAssertTrue(app.buttons["pro-done"].waitForExistence(timeout: 5))
        app.buttons["pro-done"].tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10), "The choice must be kept")
        sleep(1)
        capture("9 Other place")
    }

    private func chooseOther() {
        sleep(1)
        app.buttons["save-as"].firstMatch.tap()
        let other = app.buttons["Other (Pro)"]
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
