import XCTest

/// First launch shows a short welcome. After that, Home is the first screen.
@MainActor
final class OnboardingUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    func testFirstRunCanBeFinishedAndOpenedAgainFromSettings() {
        app.launchArguments = ["-uiTesting", "-showOnboarding", "-resetOnboarding"]
        app.launch()
        XCTAssertTrue(app.buttons["get-started"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Wake before your stop"].exists)
        XCTAssertTrue(app.staticTexts["Pick your stop"].exists)
        XCTAssertTrue(app.buttons["skip-onboarding"].exists)
        app.buttons["get-started"].tap()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["get-started"].exists)

        app.terminate()
        app.launchArguments = ["-uiTesting", "-showOnboarding"]
        app.launch()
        XCTAssertTrue(app.buttons["where-to"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["get-started"].exists)

        app.buttons["settings"].tap()
        let help = app.buttons["how-it-works"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.tap()
        XCTAssertTrue(app.buttons["close-onboarding"].waitForExistence(timeout: 5))
        app.buttons["close-onboarding"].tap()
        XCTAssertTrue(help.waitForExistence(timeout: 5))

        // On smaller iPhones this row starts below the bottom of the screen.
        let privacy = app.buttons["privacy-policy"]
        for _ in 0..<3 where !privacy.exists || !privacy.isHittable { app.swipeUp() }
        privacy.tap()
        XCTAssertTrue(app.descendants(matching: .any)["privacy-policy-page"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["TripAlarm does not collect, sell or share your personal data. It has no account, no ads, no analytics and no server."].exists)
    }
}
