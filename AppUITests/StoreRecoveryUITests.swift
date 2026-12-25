import XCTest

/// When the saved data can't be opened, the app shows the recovery screen instead of crashing.
final class StoreRecoveryUITests: XCTestCase {
    func testRecoveryScreenInsteadOfACrash() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UITestInMemory", "-UITestBypassAuth", "-UITestStoreFailure"]
        app.launch()
        let unlock = app.buttons["recoveryUnlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        unlock.tap()
        XCTAssertTrue(app.buttons["Start fresh from a backup file"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }
}
