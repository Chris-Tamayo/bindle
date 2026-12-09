import XCTest

/// PRD: the free tier holds 3 binders; the 4th opens the paywall, which
/// can always be closed, and subscribing lets the user carry on.
final class PaywallUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFourthBinderShowsPaywall() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()

        for title in ["One", "Two", "Three"] {
            createBinder(title, in: app)
            XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(app.staticTexts["3 of 3 free binders used"].waitForExistence(timeout: 5))

        app.buttons["binders.new"].tap()
        let subscribe = app.buttons["paywall.subscribe"]
        XCTAssertTrue(subscribe.waitForExistence(timeout: 5), "the 4th binder opens the paywall")
        XCTAssertTrue(app.staticTexts["$4.99/month"].exists)

        app.buttons["paywall.close"].tap()
        XCTAssertFalse(subscribe.waitForExistence(timeout: 2))

        app.buttons["binders.new"].tap()
        XCTAssertTrue(subscribe.waitForExistence(timeout: 5))
        subscribe.tap()
        XCTAssertFalse(app.staticTexts["3 of 3 free binders used"].waitForExistence(timeout: 3), "Pro hides the free-tier meter")
        createBinder("Four", in: app)
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5), "Pro can make a 4th binder")
    }

    @MainActor
    func testProfileShowsCommunityRules() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Profile"].tap()
        let rules = app.buttons["profile.rules"]
        if !rules.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(rules.waitForExistence(timeout: 5))
        rules.tap()
        XCTAssertTrue(app.staticTexts["Keep it kind"].waitForExistence(timeout: 5))
    }

    private func createBinder(_ title: String, in app: XCUIApplication) {
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(title)
        app.alerts.buttons["Create"].tap()
    }
}
