import XCTest

/// Profile tab (owner, 2026-12-15): who you are, your public binders and
/// pages, and Saved; everything else sits in Settings behind the gear.
final class ProfileUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testProfileShowsOnlyPublicWorkAndOpensSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["profile.name"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["profile.name"].label, "Not signed in")
        XCTAssertTrue(app.buttons["profile.signIn"].exists, "signed out, the header offers sign-in")
        XCTAssertEqual(app.staticTexts["profile.counts"].label, "0 public binders · 0 public pages")

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Johto")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["profile.counts"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["profile.counts"].label, "0 public binders · 0 public pages",
                       "a binder with no published page stays off your profile")
        XCTAssertTrue(app.staticTexts["No public binders yet"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["profile.binder.Johto"].exists)

        app.buttons["profile.segment.Pages"].tap()
        XCTAssertTrue(app.staticTexts["No public pages yet"].appears(timeout: 5), "unpublished pages stay off your profile")

        app.buttons["profile.segment.Saved"].tap()
        XCTAssertTrue(app.staticTexts["Save pages and binders"].appears(timeout: 5), "signed out, Saved offers sign-in")

        app.buttons["profile.settings"].tap()
        let rules = app.buttons["profile.rules"]
        if !rules.appears(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(rules.appears(timeout: 5), "legal and community moved into Settings")
        XCTAssertTrue(app.navigationBars.buttons["nav.back"].appears(timeout: 5))
        app.navigationBars.buttons["nav.back"].tap()
        XCTAssertTrue(app.buttons["profile.settings"].appears(timeout: 5))
    }
}
