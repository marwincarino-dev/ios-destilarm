import CoreLocation
import XCTest

/// Opens the map before location has ever been allowed.
@MainActor
final class MapPermissionUITests: XCTestCase {
    func testMapAsksForLocationAndThenShowsIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.resetAuthorizationStatus(for: .location)
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 14.5547, longitude: 121.0244))
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        app.buttons["where-to"].tap()
        XCTAssertTrue(app.buttons["Choose on map"].waitForExistence(timeout: 5))
        sleep(2)
        app.buttons["Choose on map"].tap()

        let allow = springboard.buttons["Allow While Using App"]
        XCTAssertTrue(allow.waitForExistence(timeout: 8), "Opening the map should ask for location")
        allow.tap()

        XCTAssertTrue(app.buttons["Use This Place"].wait(for: \.isEnabled, toEqual: true, timeout: 20))
        XCTAssertTrue(app.buttons["recenter"].waitForExistence(timeout: 5))
        sleep(2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Map after allowing location"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
