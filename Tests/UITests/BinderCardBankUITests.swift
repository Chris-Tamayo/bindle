import XCTest

/// The card bank belongs to the binder (owner, 2026-12-15): a card banked on
/// one page is ready for any page in the binder. Tap a bank card to put it in
/// the next empty pocket; its x removes it.
final class BinderCardBankUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBankIsSharedByEveryPageInTheBinder() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        app.fillNewBinder("Fire")
        bank(["Entei": "neo3-6", "Charmander": "base1-46"], app)

        // Page 2 sees the cards banked on page 1.
        let back = app.navigationBars.buttons["nav.back"]
        back.tap()
        let addPage = app.buttons["binder.addPage"]
        XCTAssertTrue(addPage.appears(timeout: 5))
        addPage.tap()
        let second = app.buttons["page.Page 2"]
        XCTAssertTrue(second.appears(timeout: 5))
        for _ in 0..<3 where !second.isHittable { app.swipeUp() }
        second.tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        let entei = bankCard("neo3-6", app)
        XCTAssertTrue(entei.exists, "a card banked on page 1 is in page 2's bank")
        snapshot(app, "binder-bank-page-2")
        try audit(app, screen: "Binder card bank")

        // A tap puts it in the next empty pocket and takes it out of the bank.
        entei.tap()
        XCTAssertTrue(app.descendants(matching: .any)["bank.card.neo3-6"].firstMatch.waitForNonExistence(timeout: 5))

        // The x removes a card from the bank.
        let remove = app.buttons["bank.remove.base1-46"]
        XCTAssertTrue(remove.appears(timeout: 5))
        XCTAssertEqual(remove.label, "Remove Charmander from bank")
        remove.tap()
        XCTAssertTrue(app.staticTexts["bank.empty"].appears(timeout: 5), "the bank is empty")

        // Entei went in the first pocket.
        let pocket = app.descendants(matching: .any)["slot.0"].firstMatch
        for _ in 0..<3 where !pocket.isHittable { app.swipeDown() }
        let placed = NSPredicate(format: "label CONTAINS %@", "Entei")
        wait(for: [expectation(for: placed, evaluatedWith: pocket)], timeout: 5)

        // Page 1 shares the same, now empty, bank.
        back.tap()
        let first = app.buttons["page.Page 1"]
        for _ in 0..<3 where !first.isHittable { app.swipeUp() }
        first.tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        let empty = app.staticTexts["bank.empty"]
        for _ in 0..<3 where !empty.exists { app.swipeUp() }
        XCTAssertTrue(empty.exists, "page 1 shares the binder's bank")
    }

    // MARK: Helpers

    /// Adds cards to the open page's bank through its Add button.
    @MainActor
    private func bank(_ ids: [String: String], _ app: XCUIApplication) {
        let add = app.buttons["bank.add"]
        XCTAssertTrue(add.appears(timeout: 5))
        for _ in 0..<3 where !add.isHittable { app.swipeUp() }
        add.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        for (name, id) in ids.sorted(by: { $0.key < $1.key }) {
            searchField.tap()
            let clear = searchField.buttons["Clear text"]
            if clear.exists { clear.tap() }
            searchField.typeText(name)
            let pick = app.buttons["pick.\(id)"]
            XCTAssertTrue(pick.appears(timeout: 5), name)
            pick.tap()
        }
        app.buttons["picker.add"].tap()
        if app.buttons["picker.done"].appears(timeout: 2) { app.buttons["picker.done"].tap() }
        for id in ids.values { XCTAssertTrue(bankCard(id, app).exists, id) }
    }

    @MainActor
    private func bankCard(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        // The bank sits below the pockets, out of view (and out of the
        // accessibility tree) until scrolled to.
        let card = app.descendants(matching: .any)["bank.card.\(id)"].firstMatch
        for _ in 0..<3 where !card.exists { app.swipeUp() }
        XCTAssertTrue(card.appears(timeout: 5), id)
        for _ in 0..<3 where !card.isHittable { app.swipeUp() }
        return card
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast comes from DesignTokenTests (exact), as in AccessibilityAuditTests.
        var types = XCUIAccessibilityAuditType.all
        types.remove(.contrast)
        types.remove(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            AuditIssueLog.record(issue, screen: screen)
            return false
        }
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
