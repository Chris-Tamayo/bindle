import XCTest

/// Top pages on Discover (owner, 2026-12-15): most saved this week, this
/// month and of all time, instead of weekly themes.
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
            let top = app.buttons["discover.top"]
            XCTAssertTrue(top.appears(timeout: 5), "Top sits beside page search")
            XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
            try audit(app, screen: "Discover with Top (\(mode))")
            snapshot(app, "discover-top-\(mode)")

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

    /// A backend without top_pages yet: Discover leaves Top out, quietly.
    @MainActor
    func testNoTopWhenTheBackendLacksIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-no-top"]
        app.launch()
        app.tabBars.buttons["Discover"].tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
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
