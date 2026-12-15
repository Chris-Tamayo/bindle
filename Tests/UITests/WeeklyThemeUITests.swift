import XCTest

/// PRD v1.1: weekly themes and theme pages, with Discover's entry point.
final class WeeklyThemeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testThemeFromDiscoverInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()

            app.tabBars.buttons["Discover"].tap()
            let banner = app.buttons["discover.theme"]
            XCTAssertTrue(banner.appears(timeout: 5), "Discover shows the running theme")
            XCTAssertTrue(banner.label.contains("Eeveelutions week"))
            XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5), "the feed still shows below")
            try audit(app, screen: "Discover with theme (\(mode))")
            snapshot(app, "discover-theme-\(mode)")

            banner.tap()
            XCTAssertTrue(app.staticTexts["Eevee and its evolutions, any era, one page."].appears(timeout: 5))
            XCTAssertTrue(app.staticTexts["theme.howToJoin"].exists)
            XCTAssertTrue(app.buttons["themePage.Eeveelutions"].appears(timeout: 5), "the theme's pages")
            try audit(app, screen: "Theme (\(mode))")
            snapshot(app, "theme-\(mode)")

            app.buttons["theme.sort.Newest"].tap()
            XCTAssertTrue(app.buttons["theme.sort.Newest"].isSelected)
            XCTAssertTrue(app.buttons["themePage.Eeveelutions"].appears(timeout: 5))

            let earlier = app.buttons["theme.earlier.starters"]
            XCTAssertTrue(earlier.appears(timeout: 5), "earlier themes under the running one")
            earlier.tap()
            XCTAssertTrue(app.buttons["themePage.Kanto starters"].appears(timeout: 5))
            XCTAssertFalse(app.staticTexts["theme.howToJoin"].exists, "a past theme can't be joined")
            app.terminate()
        }
    }

    /// Before the backend has themes (or between themes), Discover has no entry point.
    @MainActor
    func testNoThemeNoBanner() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-no-theme"]
        app.launch()
        app.tabBars.buttons["Discover"].tap()
        XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["discover.theme"].exists)
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast is checked exactly in unit tests (DesignTokenTests), as in AccessibilityAuditTests.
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
