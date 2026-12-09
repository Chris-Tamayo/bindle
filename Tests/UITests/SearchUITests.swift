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
        app.buttons["Cards"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "Search tab shows a search field")
        searchField.tap()
        searchField.typeText("entie")

        XCTAssertTrue(app.buttons["search.card.neo3-6"].waitForExistence(timeout: 5), "typo still finds Entei")
    }

    /// PRD acceptance: search "Entei" and see public pages that include it.
    @MainActor
    func testSearchEnteiShowsPages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")

        let result = app.buttons["pageResult.Legendary beasts"]
        XCTAssertTrue(result.waitForExistence(timeout: 5), "a page with Entei is found")
        result.tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].waitForExistence(timeout: 5))
    }
}
