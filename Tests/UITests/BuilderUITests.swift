import XCTest

/// PRD testing requirement: build a 3x3 page and mark a card owned.
final class BuilderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBuildPageAndMarkOwned() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Legendary beasts")
        app.alerts.buttons["Create"].tap()

        // Lands in the builder for the binder's first (3x3) page.
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0/0 owned")

        app.descendants(matching: .any)["slot.4"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["card.neo4-6"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()

        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0/1 owned")

        app.descendants(matching: .any)["slot.4"].firstMatch.tap()
        app.buttons["Mark owned"].tap()
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "1/1 owned")
    }
}
