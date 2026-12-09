import XCTest

/// Redesigned card detail: "Add to page" from search puts the card in the
/// first empty pocket of a chosen page as wanted, and the bookmark adds it
/// to the wishlist.
final class CardDetailUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAddToPageAndWishlistFromCardDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        // A binder with an empty page to add into.
        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Beasts")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["search.card.neo3-6"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()

        let add = app.buttons["cardDetail.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let page = app.buttons["addToPage.Page 1"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        page.tap()
        XCTAssertTrue(app.staticTexts["cardDetail.added"].waitForExistence(timeout: 5), "confirms where it went")
        XCTAssertTrue(app.staticTexts["cardDetail.binders"].exists, "now in 1 of your binders")

        let bookmark = app.buttons["cardDetail.wishlist"]
        XCTAssertEqual(bookmark.label, "Add to wishlist")
        bookmark.tap()
        XCTAssertEqual(bookmark.label, "Remove from wishlist")
    }

    /// Card detail links to the public pages that use the card.
    @MainActor
    func testSeePagesWithThisCard() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["search.card.neo3-6"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()

        let link = app.buttons["cardDetail.seeAllPages"]
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.waitForExistence(timeout: 5), "card detail links to pages with the card")
        link.tap()
        XCTAssertTrue(app.buttons["pageResult.Legendary beasts"].waitForExistence(timeout: 5))
    }
}
