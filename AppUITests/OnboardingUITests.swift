import XCTest

/// Runs against a throwaway in-memory store (-UITestInMemory). Face ID can't
/// be performed in UI tests, so -UITestBypassAuth makes "Unlock" succeed.
final class OnboardingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestInMemory", "-UITestBypassAuth"] + extra
        app.launch()
        return app
    }

    private func next(_ app: XCUIApplication) {
        let button = app.buttons["onboardingNext"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    func testCompletingOnboardingShowsToday() {
        let app = launch()
        next(app)                                               // Welcome
        let accept = app.switches["acceptDisclaimer"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        accept.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        next(app)                                               // Health
        next(app)                                               // Privacy
        next(app)                                               // Lock
        let name = app.textFields["nameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Sam")
        next(app)                                               // Profile
        next(app)                                               // Goals
        next(app)                                               // Experience
        next(app)                                               // Equipment
        next(app)                                               // Schedule
        next(app)                                               // Program (Option B preselected)
        next(app)                                               // Check-in
        next(app)                                               // Nutrition
        next(app)                                               // Review -> Start my plan
        let nextSession = app.buttons["nextSession"]
        XCTAssertTrue(nextSession.waitForExistence(timeout: 10))
        XCTAssertTrue(nextSession.label.contains("Full Body A"), nextSession.label)

        // Today keeps the workout, food and check-in; habits, sleep and wellness live on Progress.
        let habits = app.staticTexts.matching(NSPredicate(format: "label == %@", "DAILY HABITS")).firstMatch
        XCTAssertTrue(app.buttons["todayCheckIn"].exists)
        XCTAssertFalse(app.buttons["wellnessTools"].exists)
        XCTAssertFalse(habits.exists)
        app.tabBars.buttons["Progress"].firstMatch.tap()
        XCTAssertTrue(habits.waitForExistence(timeout: 5))
        let wellness = app.buttons["wellnessTools"]
        if !wellness.exists { app.swipeUp() }
        XCTAssertTrue(wellness.waitForExistence(timeout: 5))
    }

    func testLockScreenUnlocks() {
        let app = launch(["-UITestForceLock"])
        let unlock = app.buttons["unlockButton"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboardingNext"].waitForExistence(timeout: 5))
    }
}
