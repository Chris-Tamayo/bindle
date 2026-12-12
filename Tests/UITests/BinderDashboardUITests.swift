import XCTest

/// PRD v1.4 M: a binder shows progress, its pages with Add page, the master
/// set action, and the missing cards, all on one screen.
final class BinderDashboardUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBinderShowsPagesCompleteSetAndMissing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Johto")
        app.alerts.buttons["Create"].tap()
        // A tap right after typing can be dropped while the keyboard settles.
        if !app.staticTexts["builder.progress"].waitForExistence(timeout: 3), app.alerts.buttons["Create"].exists {
            app.alerts.buttons["Create"].tap()
        }

        // Add a wanted card on the first page, then go back to the binder.
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let picked = Self.pickEntei(in: app)
        XCTAssertTrue(picked)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let progress = app.staticTexts["binder.progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "0 of 1 · 0%")
        XCTAssertTrue(app.buttons["binder.startMasterSet"].exists, "a quiet way to start a master set")

        app.swipeUp()
        XCTAssertTrue(app.buttons["binder.missing.Entei"].waitForExistence(timeout: 5), "missing cards are listed")
        app.buttons["binder.missing.Entei"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5), "a missing card opens its page")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.swipeDown()
        let addTile = app.buttons["binder.addPageTile"]
        XCTAssertTrue(addTile.waitForExistence(timeout: 5))
        addTile.tap()
        XCTAssertTrue(app.buttons["page.Page 2"].waitForExistence(timeout: 5))

        // The binder's eye shows the design alone and carries into its pages.
        let binderEye = app.buttons["binder.designView"]
        XCTAssertEqual(binderEye.value as? String, "Off")
        binderEye.tap()
        XCTAssertEqual(binderEye.value as? String, "On")
        XCTAssertFalse(app.staticTexts["binder.progress"].exists, "design view hides progress and missing")
        app.buttons["page.Page 1"].tap()
        let pageEye = app.buttons["builder.designView"]
        XCTAssertTrue(pageEye.waitForExistence(timeout: 5))
        XCTAssertEqual(pageEye.value as? String, "On", "a page opened in design view stays in design view")
        XCTAssertFalse(app.staticTexts["builder.progress"].exists)
        pageEye.tap()
        XCTAssertEqual(pageEye.value as? String, "Off")
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
    }

    /// PRD v1.4 B: a Master set lays out every pack printing and shows
    /// Standard progress separately.
    @MainActor
    func testStartMasterTierSet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Kanto")
        app.alerts.buttons["Create"].tap()
        // Wait for the builder before going back, or the tap can land mid-push.
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let start = app.buttons["binder.startMasterSet"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        // Set rows carry a picture now, so 151 starts below the fold, where the
        // sheet's search field can cover it. Find it the way a person would.
        XCTAssertTrue(app.buttons["masterSet.set.Base Set"].waitForExistence(timeout: 5))
        let find = app.searchFields["Find a set"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        find.tap()
        find.typeText("151")
        let set = app.buttons["masterSet.set.151"]
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        set.tap()

        let master = app.buttons["Master · 14"]
        XCTAssertTrue(master.waitForExistence(timeout: 5), "tiers show how many cards each lays out")
        XCTAssertTrue(app.buttons["Grand Master · 16"].exists)
        master.tap()
        XCTAssertEqual(app.staticTexts["masterSet.count"].label,
                       "14 cards on 2 pages, in set order. Every card starts as wanted.")
        app.buttons["masterSet.create"].tap()

        let progress = app.staticTexts["masterSet.progress"]
        for _ in 0..<3 where !progress.exists { app.swipeUp() }
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "0 of 14 · 0%")
        XCTAssertEqual(app.staticTexts["masterSet.progress.standard"].label, "Standard: 0 of 8 · 0%")
    }

    /// Works with both the single and the multi-select card picker.
    @MainActor
    private static func pickEntei(in app: XCUIApplication) -> Bool {
        let searchField = app.searchFields.firstMatch
        guard searchField.waitForExistence(timeout: 5) else { return false }
        searchField.tap()
        searchField.typeText("Entei")
        let multi = app.buttons["pick.neo3-6"]
        let single = app.buttons["card.neo3-6"]
        guard multi.waitForExistence(timeout: 5) || single.exists else { return false }
        if multi.exists {
            multi.tap()
            app.buttons["picker.add"].tap()
            app.buttons["picker.done"].tap()
        } else {
            single.tap()
        }
        return app.staticTexts["builder.progress"].waitForExistence(timeout: 5)
    }
}
