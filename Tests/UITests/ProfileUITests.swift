import XCTest

/// Profile tab (owner, 2026-12-12): who you are plus your binders and pages;
/// everything else sits in Settings behind the gear.
final class ProfileUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testProfileShowsBindersPagesAndOpensSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["profile.name"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["profile.name"].label, "Not signed in")
        XCTAssertTrue(app.buttons["profile.signIn"].exists, "signed out, the header offers sign-in")
        XCTAssertEqual(app.staticTexts["profile.counts"].label, "0 binders · 0 pages")

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Johto")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["profile.counts"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["profile.counts"].label, "1 binder · 1 page")
        XCTAssertTrue(app.buttons["profile.binder.Johto"].appears(timeout: 5))

        app.buttons["profile.segment.Pages"].tap()
        XCTAssertTrue(app.buttons["pages.item.Page 1"].appears(timeout: 5), "your pages are on your profile")

        app.buttons["profile.settings"].tap()
        let rules = app.buttons["profile.rules"]
        if !rules.appears(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(rules.appears(timeout: 5), "legal and community moved into Settings")
        XCTAssertTrue(app.navigationBars.buttons["nav.back"].appears(timeout: 5))
        app.navigationBars.buttons["nav.back"].tap()
        XCTAssertTrue(app.buttons["profile.settings"].appears(timeout: 5))
    }
}
