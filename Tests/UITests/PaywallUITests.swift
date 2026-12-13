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
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(app.staticTexts["3 of 3 free binders used"].appears(timeout: 5))

        app.buttons["binders.new"].tap()
        let subscribe = app.buttons["paywall.subscribe"]
        XCTAssertTrue(subscribe.appears(timeout: 5), "the 4th binder opens the paywall")
        XCTAssertTrue(app.staticTexts["$4.99/month"].exists)

        app.buttons["paywall.close"].tap()
        XCTAssertFalse(subscribe.appears(timeout: 2))

        app.buttons["binders.new"].tap()
        XCTAssertTrue(subscribe.appears(timeout: 5))
        subscribe.tap()
        XCTAssertFalse(app.staticTexts["3 of 3 free binders used"].appears(timeout: 3), "Pro hides the free-tier meter")
        createBinder("Four", in: app)
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5), "Pro can make a 4th binder")
    }

    /// Free binders hold 40 pages; the 41st opens the paywall, and Pro lifts it.
    @MainActor
    func testFortyFirstPageShowsPaywall() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()
        createBinder("Big", in: app)
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let add = app.buttons["binder.addPage"]
        XCTAssertTrue(add.appears(timeout: 5))
        for _ in 0..<39 { add.tap() }
        XCTAssertTrue(app.staticTexts["40 of 40 pages"].appears(timeout: 5))

        add.tap()
        let headline = app.staticTexts["paywall.headline"]
        XCTAssertTrue(headline.appears(timeout: 5), "the 41st page opens the paywall")
        XCTAssertEqual(headline.label, "This binder is full")
        app.buttons["paywall.subscribe"].tap()
        XCTAssertFalse(headline.appears(timeout: 3))

        add.tap()
        XCTAssertFalse(app.staticTexts["paywall.headline"].appears(timeout: 2), "Pro adds a 41st page")
        XCTAssertTrue(app.staticTexts["41"].appears(timeout: 5))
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
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText(title)
        app.alerts.buttons["Create"].tap()
    }
}
