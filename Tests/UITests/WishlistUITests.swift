import XCTest

/// PRD: every wanted slot appears in the wishlist; marking it obtained asks
/// first and defaults to the selected page's slot.
final class WishlistUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWantedCardAppearsAndCanBeMarkedOwned() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Beasts")
        app.alerts.buttons["Create"].tap()

        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["pick.neo3-6"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        app.buttons["picker.add"].tap()
        app.buttons["picker.done"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Wishlist"].tap()
        let entry = app.descendants(matching: .any)["wishlist.entry.Entei"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "the wanted slot is on the wishlist")
        XCTAssertTrue(app.staticTexts["No price data yet"].exists, "no prices offline, and never $0")

        // Tapping a wanted card jumps to its page.
        entry.tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5), "the row opens its page")
        app.navigationBars.buttons["nav.back"].tap()

        // Every row has Buy, and "Got it" marks it owned.
        XCTAssertTrue(app.descendants(matching: .any)["wishlist.entry.Entei"].firstMatch.waitForExistence(timeout: 5))
        entry.swipeLeft()
        let gotIt = app.buttons["Got it"]
        XCTAssertTrue(gotIt.waitForExistence(timeout: 5))
        gotIt.tap()
        let markOnPage = app.buttons["Mark owned on Page 1"]
        XCTAssertTrue(markOnPage.waitForExistence(timeout: 5))
        markOnPage.tap()
        XCTAssertTrue(app.staticTexts["Your wishlist is empty"].waitForExistence(timeout: 5), "owned cards leave the wishlist")
    }
}
