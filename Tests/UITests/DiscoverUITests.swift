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
        let page = app.buttons["pageResult.Legendary beasts"]
        XCTAssertTrue(page.appears(timeout: 5), "the first page is visible")
        XCTAssertTrue(page.label.contains("@mybinder"), "starter pages show the account that made them")
    }

    /// PRD Copy flow step 2: saving while signed out asks for sign-in first.
    @MainActor
    func testSaveAsksSignedOutUserToSignIn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Discover"].tap()
        let page = app.buttons["pageResult.Legendary beasts"]
        XCTAssertTrue(page.appears(timeout: 5))
        page.tap()
        let copy = app.buttons["page.save"].firstMatch
        XCTAssertTrue(copy.appears(timeout: 5), "feed pages can be added to your binder")
        XCTAssertEqual(copy.label, "Add to my binder")
        let save = app.buttons["page.bookmark"].firstMatch
        XCTAssertTrue(save.exists, "feed pages have a Save button")
        save.tap()
        XCTAssertTrue(
            app.staticTexts["Sign in to save this page."
                + " Your binders on this iPhone are kept and backed up privately to your account. Nothing is overwritten."]
                .appears(timeout: 5)
        )
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.buttons["page.like"].firstMatch.appears(timeout: 5), "feed pages have a Like button")
    }
}
