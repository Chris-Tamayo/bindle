import XCTest

/// Page size belongs to the binder (owner, 2026-12-15): chosen when the
/// binder is made, changed later for every page in Binder style, and never
/// asked per page. Standalone pages pick their own size and change it from
/// the page's menu. Cards that no longer fit go to the card bank.
final class PageSizeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBinderSizeAtCreationAppliesToEveryPage() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        XCTAssertTrue(app.textFields["newBinder.title"].appears(timeout: 5))
        XCTAssertTrue(app.buttons["newBinder.size.9"].isSelected, "9 pockets unless you pick another")
        XCTAssertTrue(app.staticTexts["New binder"].exists)
        // The name field isn't focused on open, so the audit sees our sheet,
        // not the system keyboard's suggestion bar.
        XCTAssertFalse(app.keyboards.firstMatch.exists, "no keyboard until you tap the name")
        try audit(app, screen: "New binder")
        snapshot(app, "new-binder")
        app.fillNewBinder("Pulls")
        let progress = app.staticTexts["builder.progress"]
        XCTAssertTrue(progress.appears(timeout: 5))
        XCTAssertEqual(progress.label, "0 of 9 owned")
        addCards(["Snorlax": "base2-11", "Vaporeon": "base2-12", "Eevee": "base2-51", "Flareon": "base2-3", "Jolteon": "base2-4"],
            order: ["Snorlax", "Vaporeon", "Eevee", "Flareon", "Jolteon"], app)
        XCTAssertFalse(app.buttons["builder.layout.9"].exists, "no per-page size in a binder")
        holdOptions(app)
        XCTAssertTrue(app.buttons["Rename page"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["Page size"].exists, "a binder's page follows the binder's size")
        app.buttons["Rename page"].tap()
        app.alerts.buttons["Cancel"].tap()

        // A new page takes the binder's size without asking.
        let back = app.navigationBars.buttons["nav.back"]
        back.tap()
        let addPage = app.buttons["binder.addPage"]
        XCTAssertTrue(addPage.appears(timeout: 5))
        addPage.tap()
        XCTAssertEqual(open("Page 2", app).label, "0 of 9 owned")
        back.tap()

        try shrinkToFourPockets(app)

        XCTAssertEqual(open("Page 1", app).label, "0 of 4 owned")
        let bank = app.descendants(matching: .any)["bank.card.base2-4"].firstMatch
        for _ in 0..<3 where !bank.exists { app.swipeUp() }
        XCTAssertTrue(bank.exists, "Jolteon, which no longer fits, is in the card bank")
        snapshot(app, "binder-page-after-resize")
        back.tap()
        XCTAssertEqual(open("Page 2", app).label, "0 of 4 owned")
    }

    @MainActor
    func testStandalonePageAsksForSizeAndChangesFromItsMenu() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.segment.Pages"].tap()
        let new = app.buttons["pages.new"]
        XCTAssertTrue(new.appears(timeout: 5))
        new.tap()
        XCTAssertTrue(app.staticTexts["New page"].appears(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "no keyboard until you tap the name")
        try audit(app, screen: "New page")
        app.fillNewBinder("Spares", pockets: 4)
        let progress = app.staticTexts["builder.progress"]
        XCTAssertTrue(progress.appears(timeout: 5))
        XCTAssertEqual(progress.label, "0 of 4 owned")

        holdOptions(app)
        let size = app.buttons["Page size"]
        XCTAssertTrue(size.appears(timeout: 5), "a standalone page's menu has Page size")
        size.tap()
        let sixteen = app.buttons["16-pocket"]
        XCTAssertTrue(sixteen.appears(timeout: 5))
        sixteen.tap()
        XCTAssertEqual(progress.label, "0 of 16 owned")
        snapshot(app, "standalone-16")
    }

    // MARK: Helpers

    /// Holds the page's options button for its menu. Pressed by coordinate:
    /// on iOS 18 XCUITest can't scroll a toolbar item "into view" first.
    @MainActor
    private func holdOptions(_ app: XCUIApplication) {
        let options = app.buttons["builder.options"]
        XCTAssertTrue(options.appears(timeout: 5))
        options.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
    }

    /// Binder style changes every page; the card that doesn't fit goes to the bank.
    @MainActor
    private func shrinkToFourPockets(_ app: XCUIApplication) throws {
        let style = app.buttons["binder.style"]
        XCTAssertTrue(style.appears(timeout: 5))
        style.tap()
        let nine = app.buttons["style.size.9"]
        XCTAssertTrue(nine.appears(timeout: 5))
        XCTAssertTrue(nine.isSelected)
        app.buttons["style.size.4"].tap()
        let warning = "1 card won't fit on 4-pocket pages and will move to this binder's card bank."
        XCTAssertTrue(app.staticTexts[warning].appears(timeout: 5))
        snapshot(app, "binder-size-confirm")
        app.buttons["Switch to 4-pocket"].tap()
        XCTAssertTrue(app.buttons["style.size.4"].isSelected)
        XCTAssertTrue(app.staticTexts["2 across, 2 down, on every page in this binder."].exists)
        try audit(app, screen: "Binder style, page size")
        snapshot(app, "binder-style-size")
        app.buttons["style.done"].tap()
    }

    /// Opens a page of the open binder in the builder; returns its progress line.
    @MainActor
    private func open(_ title: String, _ app: XCUIApplication) -> XCUIElement {
        let page = app.buttons["page.\(title)"]
        for _ in 0..<3 where !page.isHittable { app.swipeUp() }
        page.tap()
        let progress = app.staticTexts["builder.progress"]
        XCTAssertTrue(progress.appears(timeout: 5))
        return progress
    }

    @MainActor
    private func addCards(_ ids: [String: String], order: [String], _ app: XCUIApplication) {
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        for name in order {
            searchField.tap()
            let clear = searchField.buttons["Clear text"]
            if clear.exists { clear.tap() }
            searchField.typeText(name)
            let pick = app.buttons["pick.\(ids[name] ?? "")"]
            XCTAssertTrue(pick.appears(timeout: 5), name)
            pick.tap()
        }
        app.buttons["picker.add"].tap()
        if app.buttons["picker.done"].appears(timeout: 2) { app.buttons["picker.done"].tap() }
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0 of 9 owned")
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
