import XCTest

/// PRD: the free tier holds 20 pages; the 21st opens the paywall, which
/// can always be closed, and subscribing lets the user carry on.
final class PaywallUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The free plan holds 20 pages; the 21st opens the paywall, and Pro lifts it.
    @MainActor
    func testTwentyFirstPageShowsPaywall() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Collection"].tap()
        createBinder("Big", in: app)
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let add = app.buttons["binder.addPage"]
        XCTAssertTrue(add.appears(timeout: 5))
        for _ in 0..<19 { add.tap() }
        add.tap()
        let headline = app.staticTexts["paywall.headline"]
        XCTAssertTrue(headline.appears(timeout: 5), "the 21st page opens the paywall")
        XCTAssertEqual(headline.label, "You've used your 20 free pages")
        XCTAssertTrue(app.staticTexts["$4.99/month"].exists)
        app.buttons["paywall.plan.Yearly"].tap()
        XCTAssertTrue(app.staticTexts["$29.99/year"].appears(timeout: 2))
        app.buttons["paywall.close"].tap()
        XCTAssertFalse(headline.appears(timeout: 2))

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["20 of 20 free pages used"].appears(timeout: 5))
        app.tapNewBlankBinder()
        XCTAssertTrue(headline.appears(timeout: 5), "a new binder needs a page too")
        app.buttons["paywall.subscribe"].tap()
        XCTAssertFalse(app.staticTexts["20 of 20 free pages used"].appears(timeout: 3), "Pro hides the free-tier meter")
        createBinder("More", in: app)
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5), "Pro adds a 21st page")
    }

    @MainActor
    func testProfileShowsCommunityRules() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Profile"].tap()
        // Community rules live in Settings, behind the Profile gear.
        let settings = app.buttons["profile.settings"]
        XCTAssertTrue(settings.appears(timeout: 5))
        settings.tap()
        let rules = app.buttons["profile.rules"]
        if !rules.appears(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(rules.appears(timeout: 5))
        rules.tap()
        XCTAssertTrue(app.staticTexts["Keep it kind"].appears(timeout: 5))
    }

    private func createBinder(_ title: String, in app: XCUIApplication) {
        app.tapNewBlankBinder()
        app.fillNewBinder(title)
    }
}
