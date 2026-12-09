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
            let element = issue.element
            // Apple-drawn controls we can't restyle: tab bar, status bar,
            // Sign in with Apple, and List section headers (system-uppercased).
            let label = element?.label ?? ""
            let isSystem = element?.elementType == .tabBar || element?.elementType == .statusBar
                || element?.elementType == .searchField
                || label == "Sign in with Apple"
                || (!label.isEmpty && label == label.uppercased() && label.rangeOfCharacter(from: .letters) != nil)
            if isSystem {
                XCTContext.runActivity(named: "Ignored system issue on \(screen): \(issue.compactDescription) [\(label)]") { _ in }
            }
            return isSystem
        }
    }
}
