import XCTest

final class LaunchTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchShowsFiveTabs() throws {
        let app = XCUIApplication()
        app.launch()
        for title in ["Discover", "Search", "Binders", "Wishlist", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[title].waitForExistence(timeout: 5), "Missing tab \(title)")
        }
        app.tabBars.buttons["Binders"].tap()
        XCTAssertTrue(app.navigationBars["Binders"].waitForExistence(timeout: 5))
    }
}
