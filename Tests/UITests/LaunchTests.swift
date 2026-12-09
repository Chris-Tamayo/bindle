import XCTest

final class LaunchTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchShowsFiveTabs() throws {
        let app = XCUIApplication()
        app.launch()
        // A real first launch shows onboarding over the tabs; skip it.
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        for title in ["Discover", "Search", "Binders", "Wishlist", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[title].waitForExistence(timeout: 5), "Missing tab \(title)")
        }
        app.tabBars.buttons["Binders"].tap()
        XCTAssertTrue(app.navigationBars["Binders"].waitForExistence(timeout: 5))
    }
}
