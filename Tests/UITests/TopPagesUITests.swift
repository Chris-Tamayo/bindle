import XCTest

/// Discover's tabs (owner, 2026-12-15, option A): Popular, This week, New;
/// and Top pages (most saved this week, this month and of all time), reached
/// from This week.
final class TopPagesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTopFromDiscoverInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()

            app.tabBars.buttons["Discover"].tap()
            XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
            let weekTab = app.buttons["discover.tab.This week"]
            XCTAssertTrue(weekTab.appears(timeout: 5), "This week sits beside Popular")
            XCTAssertTrue(app.buttons["discover.tab.Popular"].isSelected)
            weekTab.tap()
            let rank = app.staticTexts["feed.rank"].firstMatch
            XCTAssertTrue(rank.appears(timeout: 5), "This week ranks its pages")
            XCTAssertTrue(rank.label.hasPrefix("#1 · "), rank.label)
            XCTAssertTrue(rank.label.contains("saves this week"), rank.label)
            let top = app.buttons["discover.top"]
            XCTAssertTrue(top.appears(timeout: 5), "This week links to month and all time")
            try audit(app, screen: "Discover This week (\(mode))")
            snapshot(app, "discover-week-\(mode)")

            top.tap()
            let first = app.buttons["top.page.1"]
            XCTAssertTrue(first.appears(timeout: 5))
            XCTAssertTrue(app.buttons["top.period.This week"].isSelected)
            XCTAssertTrue(first.label.hasPrefix("Number 1, Legendary beasts"), first.label)
            XCTAssertTrue(first.label.contains("saves this week"), first.label)
            try audit(app, screen: "Top this week (\(mode))")
            snapshot(app, "top-week-\(mode)")

            app.buttons["top.period.All time"].tap()
            XCTAssertTrue(app.buttons["top.period.All time"].isSelected)
            XCTAssertTrue(app.buttons["top.page.1"].label.hasPrefix("Number 1, ポケモンカード151"), app.buttons["top.page.1"].label)
            app.buttons["top.period.This month"].tap()
            XCTAssertTrue(app.buttons["top.page.1"].label.contains("this month"))

            app.buttons["top.page.1"].tap()
            XCTAssertTrue(app.buttons["page.save"].firstMatch.appears(timeout: 5), "a ranked page opens")
            app.terminate()
        }
    }

    @MainActor
    func testNewTabShowsNewestPages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Discover"].tap()
        let newTab = app.buttons["discover.tab.New"]
        XCTAssertTrue(newTab.appears(timeout: 5))
        newTab.tap()
        XCTAssertTrue(newTab.isSelected)
        // The sample pages' newest is the first recipe.
        XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
        XCTAssertFalse(app.staticTexts["feed.rank"].exists, "New isn't ranked")
        try audit(app, screen: "Discover New")
        snapshot(app, "discover-new")
        app.buttons["discover.tab.Popular"].tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
    }

    /// A backend without top_pages or new_pages yet: Discover shows Popular
    /// only, with no tabs, quietly.
    @MainActor
    func testNoTopWhenTheBackendLacksIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-no-top"]
        app.launch()
        app.tabBars.buttons["Discover"].tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["discover.tab.This week"].exists)
        XCTAssertFalse(app.buttons["discover.tab.Popular"].exists)
        XCTAssertFalse(app.buttons["discover.top"].exists)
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
