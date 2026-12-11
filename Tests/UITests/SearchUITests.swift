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

    /// Card results show a skeleton grid while loading, then the real cards.
    @MainActor
    func testCardSearchShowsSkeletonWhileLoading() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-slow-catalog"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        // Nothing loads until you type: the tab opens on a hint.
        XCTAssertTrue(app.staticTexts["Find a card"].waitForExistence(timeout: 3), "search starts empty")
        let skeleton = app.descendants(matching: .any)["skeleton"]
        XCTAssertFalse(skeleton.exists)

        let searchField = app.searchFields.firstMatch
        searchField.tap()
        searchField.typeText("Entei")
        XCTAssertTrue(skeleton.waitForExistence(timeout: 3), "a skeleton shows while cards load")
        XCTAssertEqual(skeleton.label, "Loading cards")
        XCTAssertTrue(app.buttons["search.card.neo3-6"].waitForExistence(timeout: 10), "results replace the skeleton")
        XCTAssertFalse(skeleton.exists)
    }

    /// PRD acceptance: search "Entei" and see public pages that include it.
    /// Page search lives on Discover; the Search tab is cards only.
    @MainActor
    func testSearchEnteiShowsPages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        XCTAssertFalse(app.buttons["Pages"].exists, "the Search tab has no Cards/Pages toggle")
        app.tabBars.buttons["Discover"].tap()
        let open = app.buttons["discover.search"]
        XCTAssertTrue(open.waitForExistence(timeout: 5), "Discover has a page search bar")
        open.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")

        let result = app.buttons["pageResult.Legendary beasts"]
        XCTAssertTrue(result.waitForExistence(timeout: 5), "a page with Entei is found")
        result.tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].waitForExistence(timeout: 5))
    }

    /// Redesign: the toggle switches results between 3 across, 2 across and a list.
    @MainActor
    func testCardResultsLayoutToggle() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")

        XCTAssertTrue(app.buttons["search.card.neo3-6"].waitForExistence(timeout: 5))
        // The choice persists between launches, so start from 3 across explicitly.
        app.buttons["search.layout.three"].tap()
        XCTAssertTrue(app.buttons["search.layout.three"].isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["search.grid"].exists)

        app.buttons["search.layout.list"].tap()
        XCTAssertTrue(app.buttons["search.layout.list"].isSelected)
        XCTAssertFalse(app.descendants(matching: .any)["search.grid"].exists, "list layout drops the grid")
        XCTAssertTrue(app.buttons["search.card.neo3-6"].exists)

        app.buttons["search.layout.two"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["search.grid"].waitForExistence(timeout: 3))
        app.buttons["search.card.neo3-6"].tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5), "a grid cell opens card detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["search.layout.three"].tap()
    }

    /// At the largest text size, card results are a readable list and the
    /// 2 / 3 / list toggle steps aside instead of covering the filter chips.
    @MainActor
    func testCardResultsAtLargestTextSizeUseTheList() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")

        XCTAssertTrue(app.buttons["search.card.neo3-6"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["search.grid"].exists, "grid falls back to the list")
        XCTAssertFalse(app.buttons["search.layout.three"].exists, "layout toggle is hidden")
    }

    /// The set filter opens a list of sets with pictures; picking one filters results.
    @MainActor
    func testSetFilterPicksFromSetList() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let filter = app.buttons["search.setFilter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.tap()
        let neo = app.buttons["setPicker.set.Neo Revelation"]
        XCTAssertTrue(neo.waitForExistence(timeout: 5), "set list shows each set")
        neo.tap()
        XCTAssertTrue(app.buttons["search.card.neo3-6"].waitForExistence(timeout: 5), "Entei is in Neo Revelation")
        XCTAssertEqual(filter.label, "Set filter, Neo Revelation")
    }
}
