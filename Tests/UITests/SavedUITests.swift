import XCTest

/// Save is a bookmark you can undo, for pages and binders, listed on
/// Profile › Saved; a saved page leads to its creator, their binder, and
/// Add to my binder (owner, 2026-12-15).
final class SavedUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSavePageAndBinderThenFindThemInSaved() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-signed-in"]
        app.launch()

        app.tabBars.buttons["Profile"].tap()
        app.buttons["profile.segment.Saved"].tap()
        XCTAssertTrue(app.staticTexts["Nothing saved yet"].appears(timeout: 5))

        app.tabBars.buttons["Discover"].tap()
        let page = app.buttons["pageResult.Legendary beasts"]
        XCTAssertTrue(page.appears(timeout: 5))
        page.tap()
        let save = app.buttons["page.bookmark"].firstMatch
        XCTAssertTrue(save.appears(timeout: 5))
        XCTAssertTrue(save.label.hasPrefix("Save,"), "unsaved: \(save.label)")
        save.tap()
        XCTAssertTrue(app.buttons["page.bookmark"].firstMatch.label.hasPrefix("Saved,"), "Save fills in at once")

        app.tabBars.buttons["Profile"].tap()
        let saved = app.buttons["saved.page.Legendary beasts"]
        XCTAssertTrue(saved.appears(timeout: 5), "the saved page is in Saved")
        saved.tap()

        XCTAssertTrue(app.buttons["page.save"].appears(timeout: 5))
        XCTAssertEqual(app.buttons["page.save"].label, "Add to my binder")
        XCTAssertEqual(app.buttons["page.bookmark"].label, "Saved, tap to unsave")
        let binderLink = app.buttons["publicPage.binder"]
        XCTAssertTrue(binderLink.exists, "a saved page links to the binder it's in")
        binderLink.tap()

        XCTAssertTrue(app.staticTexts["publicBinder.title"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["publicBinder.title"].label, "Starter picks")
        XCTAssertTrue(app.buttons["publicBinder.page.Kanto starters"].exists, "the binder shows its public pages")
        app.buttons["publicBinder.save"].tap()
        XCTAssertEqual(app.buttons["publicBinder.save"].label, "Saved, tap to unsave")

        app.navigationBars.buttons["nav.back"].tap()
        XCTAssertTrue(app.buttons["page.bookmark"].appears(timeout: 5))
        app.buttons["page.bookmark"].tap()
        XCTAssertEqual(app.buttons["page.bookmark"].label, "Save", "unsaving works from the page")
        app.navigationBars.buttons["nav.back"].tap()

        XCTAssertTrue(app.buttons["saved.binder.Starter picks"].appears(timeout: 5), "the saved binder is in Saved")
        XCTAssertFalse(app.buttons["saved.page.Legendary beasts"].exists, "the unsaved page left Saved")
    }
}
