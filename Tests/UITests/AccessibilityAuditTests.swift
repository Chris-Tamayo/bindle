import XCTest

/// Xcode's accessibility audit (iOS 17) on each tab and the builder:
/// labels, Dynamic Type clipping, contrast, hit targets (PRD Phase 8).
final class AccessibilityAuditTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testMainScreensPassAudit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        for tab in ["Discover", "Search", "Binders", "Wishlist", "Profile"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.tabBars.buttons[tab].isSelected)
            try audit(app, screen: tab)
        }

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Audit")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].waitForExistence(timeout: 5))
        try audit(app, screen: "Builder")
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        try app.performAccessibilityAudit { issue in
            // System chrome we don't control (tab bar, status bar) can report
            // contrast on some simulators; everything of ours must pass.
            let isSystem = issue.element?.elementType == .tabBar || issue.element?.elementType == .statusBar
            if !isSystem { XCTContext.runActivity(named: "\(screen): \(issue.compactDescription)") { _ in } }
            return isSystem
        }
    }
}
