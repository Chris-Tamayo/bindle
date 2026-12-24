import XCTest

/// Discover's sort sheet, filters and large view (owner, 2026-12-23).
final class DiscoverSortUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSortFilterAndLargeViewInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()

            app.tabBars.buttons["Discover"].tap()
            XCTAssertTrue(app.buttons["pageResult.Legendary beasts"].appears(timeout: 5))
            let sort = app.buttons["discover.sort"]
            XCTAssertEqual(sort.label, "Sort: Popular")
            try audit(app, screen: "Discover (\(mode))")
            snapshot(app, "discover-\(mode)")

            sort.tap()
            XCTAssertTrue(app.staticTexts["Sort pages by"].appears(timeout: 5))
            XCTAssertTrue(app.buttons["Popular"].isSelected)
            snapshot(app, "discover-sort-\(mode)")
            app.buttons["Most saved this week"].tap()
            XCTAssertTrue(app.staticTexts["discover.quietNote"].appears(timeout: 5), "starter pages aren't ranked by saves")
            XCTAssertEqual(sort.label, "Sort: Most saved this week")

            app.buttons["JP"].tap()
            let japanese = app.buttons["pageResult.ポケモンカード151"]
            XCTAssertTrue(japanese.appears(timeout: 5))
            XCTAssertFalse(app.buttons["pageResult.Legendary beasts"].exists)
            japanese.tap()
            XCTAssertTrue(app.buttons["page.save"].firstMatch.appears(timeout: 5), "the large view opens on the tapped page")
            XCTAssertTrue(app.buttons["publicPage.card.0"].firstMatch.exists, "its cards can be tapped")
            try audit(app, screen: "Discover large view (\(mode))")
            snapshot(app, "discover-large-\(mode)")
            app.terminate()
        }
    }

    /// My cards is one tap: only pages with cards you own (Chris, 2026-12-24).
    @MainActor
    func testMyCardsWithNoOwnedCardsSaysHow() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Discover"].tap()
        XCTAssertTrue(app.buttons["pageResult.Legendary beasts"].appears(timeout: 5))
        let myCards = app.buttons["discover.myCards"]
        myCards.tap()
        XCTAssertTrue(app.staticTexts["No owned cards yet"].appears(timeout: 5))
        XCTAssertTrue(myCards.isSelected)
        app.buttons["Turn off My cards"].tap()
        XCTAssertTrue(app.buttons["pageResult.Legendary beasts"].appears(timeout: 5))
        XCTAssertFalse(myCards.isSelected)
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast comes from BinderStyleTests and DesignTokenTests (exact), as in AccessibilityAuditTests.
        var types = XCUIAccessibilityAuditType.all
        types.remove(.contrast)
        types.remove(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            AuditIssueLog.record(issue, screen: screen)
            let element = issue.element
            let label = element?.label ?? ""
            let isSystem = element?.elementType == .statusBar || element?.elementType == .searchField
                || (!label.isEmpty && app.navigationBars.staticTexts[label].exists)
                || (!label.isEmpty && label == label.uppercased() && label.rangeOfCharacter(from: .letters) != nil)
            if isSystem {
                XCTContext.runActivity(named: "Ignored system issue on \(screen): \(issue.compactDescription) [\(label)]") { _ in }
            }
            return isSystem
        }
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
