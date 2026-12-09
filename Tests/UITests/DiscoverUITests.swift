import XCTest

/// PRD: the feed is never blank; seed pages show when there is nothing else.
final class DiscoverUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFeedShowsSeedPages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Discover"].tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].waitForExistence(timeout: 5), "first feed page is visible")
        XCTAssertTrue(app.staticTexts["Bindle picks"].firstMatch.exists, "seed pages are labeled as seed content")
    }
}
