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
        XCTAssertTrue(app.staticTexts["MyBinder picks"].firstMatch.exists, "seed pages are labeled as seed content")
    }

    /// PRD Copy flow step 2: saving while signed out asks for sign-in first.
    @MainActor
    func testSaveAsksSignedOutUserToSignIn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Discover"].tap()
        let save = app.buttons["page.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "feed pages have a Save button")
        XCTAssertEqual(save.label, "Copy to my binder")
        save.tap()
        XCTAssertTrue(
            app.staticTexts["Sign in to save this page."
                + " Your binders on this iPhone are kept, and you choose whether to upload them. Nothing is overwritten."]
                .waitForExistence(timeout: 5)
        )
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.buttons["page.like"].firstMatch.waitForExistence(timeout: 5), "feed pages have a Like button")
    }
}
