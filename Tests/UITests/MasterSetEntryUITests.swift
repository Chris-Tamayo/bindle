import XCTest

/// Where a master set binder starts (owner, 2026-12-12): Binders' "+" menu
/// and empty state, Search's set filter, and a card's set.
final class MasterSetEntryUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBindersPlusMenuAndEmptyStateOfferBoth() throws {
        let app = launch()
        app.tabBars.buttons["Binders"].tap()
        XCTAssertEqual(app.buttons["emptyState.action"].label, "Blank binder")
        let secondary = app.buttons["emptyState.secondaryAction"]
        XCTAssertEqual(secondary.label, "Master set binder")
        XCTAssertFalse(app.buttons["binders.newMasterSet"].exists, "no separate stack button")
        snapshot(app, "binders-empty")

        app.openNewBinderMenu()
        XCTAssertTrue(app.buttons["binders.new.blank"].appears(timeout: 5))
        let master = app.buttons["binders.new.masterSet"]
        XCTAssertTrue(master.exists)
        snapshot(app, "binders-plus-menu")
        master.tapInPlace()
        XCTAssertTrue(app.buttons["masterSet.set.Base Set"].appears(timeout: 10), "the set list opens")
        // English / Japanese are the app's underline tabs, as in Binders and Wishlist.
        XCTAssertTrue(app.buttons["masterSet.language.English"].isSelected)
        snapshot(app, "master-set-english")
        app.buttons["masterSet.language.Japanese"].tap()
        XCTAssertTrue(app.buttons["masterSet.language.Japanese"].isSelected)
        XCTAssertTrue(app.staticTexts["Japanese sets are their own sets with their own numbering."].appears(timeout: 5))
        XCTAssertTrue(app.buttons["masterSet.set.Base Set"].waitForNonExistence(timeout: 10), "Japanese sets replace English ones")
        snapshot(app, "master-set-japanese")
        app.buttons["Cancel"].tap()

        secondary.tap()
        XCTAssertTrue(app.buttons["masterSet.set.Base Set"].appears(timeout: 10), "and from the empty state")
    }

    @MainActor
    func testStartFromSearchSetFilterOpensThatSet() throws {
        let app = launch()
        app.tabBars.buttons["Search"].tap()
        XCTAssertFalse(app.buttons["masterSet.start"].exists, "only once a set is picked")
        let filter = app.buttons["search.setFilter"]
        XCTAssertTrue(filter.appears(timeout: 5))
        filter.tap()
        let neo = app.buttons["setPicker.set.Neo Revelation"]
        XCTAssertTrue(neo.appears(timeout: 5))
        neo.tap()

        let start = app.buttons["masterSet.start"]
        XCTAssertTrue(start.appears(timeout: 5))
        snapshot(app, "search-set-start-master")
        start.tap()
        XCTAssertTrue(app.staticTexts["masterSet.count"].appears(timeout: 10), "straight to the set, no list")
        XCTAssertTrue(app.navigationBars["Neo Revelation"].exists)
        app.buttons["masterSet.create"].tap()
        XCTAssertTrue(app.staticTexts["masterSet.progress"].appears(timeout: 10), "the new binder opens")
        XCTAssertTrue(app.navigationBars.staticTexts["Neo Revelation"].exists || app.staticTexts["Neo Revelation"].exists)
    }

    @MainActor
    func testStartFromCardDetailUsesTheCardsSet() throws {
        let app = launch()
        app.tabBars.buttons["Search"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.appears(timeout: 5))
        search.tap()
        search.typeText("Entei")
        let entei = app.buttons["search.card.neo3-6"]
        XCTAssertTrue(entei.appears(timeout: 10))
        entei.tap()

        let start = app.buttons["masterSet.start"]
        XCTAssertTrue(start.appears(timeout: 5))
        snapshot(app, "card-detail-start-master")
        start.tap()
        XCTAssertTrue(app.staticTexts["masterSet.count"].appears(timeout: 10))
        XCTAssertTrue(app.navigationBars["Neo Revelation"].exists, "the card's set is chosen")
        // Back shows the whole list, not the same set again.
        app.navigationBars["Neo Revelation"].buttons["Back"].tap()
        XCTAssertTrue(app.buttons["masterSet.set.Base Set"].appears(timeout: 10))
    }

    @MainActor
    func testFreeLimitStillOpensThePaywall() throws {
        let app = launch()
        app.tabBars.buttons["Binders"].tap()
        for title in ["One", "Two", "Three"] {
            app.tapNewBlankBinder()
            let field = app.alerts.textFields.firstMatch
            XCTAssertTrue(field.appears(timeout: 5))
            field.typeText(title)
            app.alerts.buttons["Create"].tap()
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        app.tabBars.buttons["Search"].tap()
        app.buttons["search.setFilter"].tap()
        XCTAssertTrue(app.buttons["setPicker.set.Neo Revelation"].appears(timeout: 5))
        app.buttons["setPicker.set.Neo Revelation"].tap()
        app.buttons["masterSet.start"].tap()
        XCTAssertTrue(app.buttons["paywall.subscribe"].appears(timeout: 5), "a 4th binder needs Pro, from anywhere")
    }

    // MARK: Helpers

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        return app
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
