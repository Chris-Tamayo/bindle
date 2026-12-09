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
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0 of 9 owned")

        // "Add card" fills the first empty pocket; tapping a pocket picks that one.
        XCTAssertTrue(app.buttons["builder.addCard"].exists)
        app.descendants(matching: .any)["slot.4"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["card.neo3-6"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()

        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0 of 9 owned")

        app.descendants(matching: .any)["slot.4"].firstMatch.tap()
        let markOwned = app.buttons["Mark owned"]
        XCTAssertTrue(markOwned.waitForExistence(timeout: 5))
        markOwned.tap()
        // The label updates after the menu closes, so wait for it instead of reading it at once.
        let owned = NSPredicate(format: "label == %@", "1 of 9 owned")
        let progress = app.staticTexts["builder.progress"]
        wait(for: [expectation(for: owned, evaluatedWith: progress)], timeout: 5)
        XCTAssertEqual(progress.label, "1 of 9 owned")

        // Pockets per page: the one card moves into a free pocket, so no warning is needed.
        app.buttons["builder.layout.4"].tap()
        let fourPocket = NSPredicate(format: "label == %@", "1 of 4 owned")
        wait(for: [expectation(for: fourPocket, evaluatedWith: progress)], timeout: 5)
        XCTAssertTrue(app.buttons["builder.layout.4"].isSelected)
    }
}
