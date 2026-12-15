import XCTest

/// PRD v1.4 I: picking a card surfaces suggestions that fit the page, and a
/// suggestion joins the selection rather than going straight on the page.
final class PickerRecommendationsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPickingACardSuggestsTheSamePokemon() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Eevee page")
        app.alerts.buttons["Create"].tap()

        let start = app.buttons["blank.search"]
        XCTAssertTrue(start.appears(timeout: 5))
        // The start actions sit below the page and the docked bar: scroll to them.
        let barTop = app.buttons["builder.addCard"].frame.minY - 8
        for _ in 0..<3 where start.frame.maxY > barTop { app.swipeUp() }
        start.tap()
        XCTAssertFalse(app.descendants(matching: .any)["picker.recommended"].exists, "no suggestions before anything is picked")

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Eevee")
        let eevee = app.buttons["pick.base2-51"]
        XCTAssertTrue(eevee.appears(timeout: 5))
        eevee.tap()

        let suggestion = app.buttons["recommended.sv03.5-133"]
        XCTAssertTrue(suggestion.appears(timeout: 5), "the other Eevee is suggested")
        XCTAssertTrue(suggestion.label.contains("Same Pokémon"))
        suggestion.tap()
        XCTAssertEqual(app.staticTexts["picker.count"].label, "2 selected", "a suggestion joins the selection")
    }

    /// One Search tab: before you type it shows cards for the page, then search results.
    @MainActor
    func testSearchShowsRecommendationsUntilYouType() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Eevee page")
        app.alerts.buttons["Create"].tap()

        let start = app.buttons["blank.search"]
        XCTAssertTrue(start.appears(timeout: 5))
        let barTop = app.buttons["builder.addCard"].frame.minY - 8
        for _ in 0..<3 where start.frame.maxY > barTop { app.swipeUp() }
        start.tap()
        XCTAssertTrue(app.buttons["picker.source.Search"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["picker.source.All cards"].exists, "Search and All cards are one tab")

        let searchField = app.searchFields.firstMatch
        searchField.tap()
        searchField.typeText("Eevee")
        let eevee = app.buttons["pick.base2-51"]
        XCTAssertTrue(eevee.appears(timeout: 5))
        eevee.tap()
        app.buttons["picker.add"].tap()
        XCTAssertTrue(app.buttons["picker.add"].disappears(timeout: 5), "Add closes the picker")

        app.buttons["builder.addCard"].tap()
        let grid = app.descendants(matching: .any)["picker.recommendedGrid"]
        XCTAssertTrue(grid.appears(timeout: 10), "blank Search shows cards for the page")
        let other = app.buttons["recommended.sv03.5-133"]
        XCTAssertTrue(other.appears(timeout: 5), "the other Eevee is recommended")
        XCTAssertFalse(app.descendants(matching: .any)["picker.recommended"].exists, "no strip repeating the grid")
        other.tap()
        XCTAssertEqual(app.staticTexts["picker.count"].label, "1 selected")

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("Entei")
        XCTAssertTrue(app.buttons["pick.neo3-6"].appears(timeout: 5), "typing shows search results")
        XCTAssertFalse(grid.exists)
    }
}
