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
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Eevee page")
        app.alerts.buttons["Create"].tap()

        let start = app.buttons["blank.search"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        // The start actions sit below the page and the docked bar: scroll to them.
        let barTop = app.buttons["builder.addCard"].frame.minY - 8
        for _ in 0..<3 where start.frame.maxY > barTop { app.swipeUp() }
        start.tap()
        XCTAssertFalse(app.descendants(matching: .any)["picker.recommended"].exists, "no suggestions before anything is picked")

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Eevee")
        let eevee = app.buttons["pick.base2-51"]
        XCTAssertTrue(eevee.waitForExistence(timeout: 5))
        eevee.tap()

        let suggestion = app.buttons["recommended.sv03.5-133"]
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5), "the other Eevee is suggested")
        XCTAssertTrue(suggestion.label.contains("Same Pokémon"))
        suggestion.tap()
        XCTAssertEqual(app.staticTexts["picker.count"].label, "2 selected", "a suggestion joins the selection")
    }
}
