import XCTest

/// PRD: the Search tab finds cards by name and forgives small typos.
final class SearchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSearchTabFindsCardDespiteTypo() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "Search tab shows a search field")
        searchField.tap()
        searchField.typeText("entie")

        XCTAssertTrue(app.buttons["search.card.neo3-6"].waitForExistence(timeout: 5), "typo still finds Entei")
    }
}
