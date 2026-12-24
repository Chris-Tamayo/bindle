import XCTest

/// Redesigned card detail: "Add to page" from search puts the card in the
/// first empty pocket of a chosen page as wanted, and its buttons mark it owned
/// or add it to the wishlist.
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
        app.tabBars.buttons["Collection"].tap()
        app.tapNewBlankBinder()
        app.fillNewBinder("Beasts")
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["search.card.neo3-6"]
        XCTAssertTrue(result.appears(timeout: 5))
        result.tap()

        // Wanted on its own, before it's on any page; tapping again takes it off.
        let wishlist = app.buttons["cardDetail.wishlist"]
        XCTAssertTrue(wishlist.appears(timeout: 5))
        XCTAssertEqual(wishlist.label, "Add to wishlist")
        snapshot(app, "card-buttons")
        wishlist.tap()
        XCTAssertEqual(wishlist.label, "On wishlist")
        snapshot(app, "card-on-wishlist")
        wishlist.tap()
        XCTAssertEqual(wishlist.label, "Add to wishlist")

        let add = app.buttons["cardDetail.add"]
        XCTAssertTrue(add.appears(timeout: 5))
        add.tap()
        let page = app.buttons["addToPage.Page 1"]
        XCTAssertTrue(page.appears(timeout: 5))
        page.tap()
        XCTAssertTrue(app.staticTexts["cardDetail.added"].appears(timeout: 5), "confirms where it went")
        XCTAssertTrue(app.staticTexts["cardDetail.binders"].exists, "now in 1 of your binders")

        // The page wants it now, which puts it on the wishlist.
        XCTAssertTrue(app.staticTexts["cardDetail.wishlistReason"].exists)
        snapshot(app, "card-wanted-on-page")
        let owned = app.buttons["cardDetail.markOwned"]
        XCTAssertEqual(owned.label, "Mark as owned")
        owned.tap()
        XCTAssertEqual(owned.label, "Owned")
        XCTAssertFalse(app.staticTexts["cardDetail.wishlistReason"].exists, "owned cards leave the wishlist")
        snapshot(app, "card-owned")
    }

    /// Card detail links to the public pages that use the card.
    @MainActor
    func testSeePagesWithThisCard() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["search.card.neo3-6"]
        XCTAssertTrue(result.appears(timeout: 5))
        result.tap()

        let link = app.buttons["cardDetail.seeAllPages"]
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.appears(timeout: 5), "card detail links to pages with the card")
        link.tap()
        XCTAssertTrue(app.buttons["pageResult.Legendary beasts"].appears(timeout: 5))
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
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        app.buttons["JP"].firstMatch.tap()
        searchField.tap()
        searchField.typeText("Bellsprout")
        let result = app.buttons["search.card.tcgplayer-576610"]
        XCTAssertTrue(result.appears(timeout: 5))
        snapshot(app, "no-photo-results")
        result.tap()

        let face = app.descendants(matching: .any)["cardDetail.noPhoto"]
        XCTAssertTrue(face.appears(timeout: 5), "detail shows the no-photo face, not a blank or broken image")
        XCTAssertEqual(face.label, "Bellsprout card, no photo yet")
        XCTAssertEqual(app.buttons["cardDetail.set"].label, "Pokemon Jungle · Japanese",
                       "a card printed without a number shows its set alone")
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
