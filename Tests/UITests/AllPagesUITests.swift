import XCTest

/// PRD v1.4 N: Binders tab › Pages shows every page across binders plus
/// drafts, and New blank page makes a draft without a binder.
final class AllPagesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPagesGalleryShowsBinderPagesAndDrafts() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Kanto")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        // Back from the builder to the binder, then to the Binders tab.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars.buttons["Binders"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Binders"].tap()

        app.segmentedControls["binders.segment"].buttons["Pages"].tap()
        let binderPage = app.buttons["pages.item.Page 1"]
        XCTAssertTrue(binderPage.waitForExistence(timeout: 5), "pages inside binders are in the gallery")
        XCTAssertTrue(binderPage.label.contains("Kanto"))

        app.buttons["pages.new"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5), "a blank page opens in the builder")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let draft = app.buttons["pages.item.New page"]
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue(draft.label.contains("Draft"), "a page with no binder is a draft")
    }

    /// One search bar for Binders and Pages: it stays when switching, and
    /// filters binders by title or card.
    @MainActor
    func testSearchBarStaysAcrossSegmentsAndFiltersBinders() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Kanto")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars.buttons["Binders"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Binders"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Binders shows the search bar")
        app.segmentedControls["binders.segment"].buttons["Pages"].tap()
        XCTAssertTrue(search.exists, "the search bar stays on Pages")
        app.segmentedControls["binders.segment"].buttons["Binders"].tap()
        XCTAssertTrue(search.exists, "and back on Binders")

        search.tap()
        search.typeText("kan")
        XCTAssertTrue(app.buttons["binders.row.Kanto"].waitForExistence(timeout: 5), "title matches")
        search.typeText("zzz")
        XCTAssertTrue(app.staticTexts["binders.noMatches"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["binders.row.Kanto"].exists)
    }
}
