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

    /// A card the catalog has no photo for shows a "No photo yet" card face
    /// with its name and set, in results and on card detail.
    @MainActor
    func testCardWithoutPhotoShowsNoPhotoFace() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        app.buttons["JP"].firstMatch.tap()
        searchField.tap()
        searchField.typeText("Bellsprout")
        let result = app.buttons["search.card.tcgplayer-576610"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        snapshot(app, "no-photo-results")
        result.tap()

        let face = app.descendants(matching: .any)["cardDetail.noPhoto"]
        XCTAssertTrue(face.waitForExistence(timeout: 5), "detail shows the no-photo face, not a blank or broken image")
        XCTAssertEqual(face.label, "Bellsprout card, no photo yet")
        XCTAssertTrue(app.staticTexts["Pokemon Jungle · Japanese"].exists, "a card printed without a number shows its set alone")
        snapshot(app, "no-photo-detail")
    }

    /// Saves a screenshot when SCREENSHOT_DIR is set (design review), and always attaches it.
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
