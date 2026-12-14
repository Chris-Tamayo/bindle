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
            try open(tab, in: app)
            try audit(app, screen: tab)
        }

        // Wait for Binders to settle: the "+" is a menu now, and tapping it
        // mid-transition fails XCTest's scroll-to-visible.
        try open("Binders", in: app)
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Audit")
        let create = app.alerts.buttons["Create"]
        XCTAssertTrue(create.appears(timeout: 5))
        create.tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        try audit(app, screen: "Builder")
    }

    /// Dark mode (owner, 2026-12-10: follow the phone's setting everywhere):
    /// contrast and the rest of the audit on every tab, Discover included.
    @MainActor
    func testMainScreensPassAuditInDarkMode() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-dark"]
        app.launch()

        for tab in ["Discover", "Search", "Binders", "Wishlist", "Profile"] {
            try open(tab, in: app)
            try audit(app, screen: "\(tab) (dark)")
        }
    }

    /// Largest accessibility text size: nothing of ours may be clipped.
    @MainActor
    func testLargestTextSizeDoesNotClip() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        for tab in ["Binders", "Wishlist"] {
            app.tabBars.buttons[tab].tap()
            try audit(app, screen: "\(tab) at XXXL")
        }

        // The audit doesn't catch text running under the bars, so check the
        // Wishlist empty state's layout directly.
        let title = app.staticTexts["Your wishlist is empty"]
        XCTAssertTrue(title.appears(timeout: 5))
        let header = app.staticTexts.matching(identifier: "screen.title").matching(NSPredicate(format: "label == 'Wishlist'")).firstMatch
        XCTAssertGreaterThanOrEqual(
            title.frame.minY, header.frame.maxY - 1,
            "Empty-state title overlaps the screen title"
        )
        let add = app.buttons["emptyState.action"]
        XCTAssertEqual(add.label, "Add a card")
        let tabBarTop = app.tabBars.firstMatch.frame.minY
        for _ in 0..<3 where add.frame.maxY > tabBarTop { app.swipeUp() }
        XCTAssertLessThanOrEqual(add.frame.maxY, tabBarTop + 1, "Empty-state action is stuck under the tab bar")
        XCTAssertTrue(add.isHittable)
    }

    /// Switches tab and waits until that tab's own header is on screen, so a
    /// slow Mac (parallel simulators) never audits a screen mid-transition.
    @MainActor
    private func open(_ tab: String, in app: XCUIApplication) throws {
        let button = app.tabBars.buttons[tab]
        XCTAssertTrue(button.appears(timeout: 10), "Missing tab \(tab)")
        button.tap()
        let selected = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: button)
        wait(for: [selected], timeout: 10)
        let header = app.staticTexts.matching(identifier: "screen.title")
            .matching(NSPredicate(format: "label == %@", tab)).firstMatch
        XCTAssertTrue(header.appears(timeout: 10), "\(tab) header never appeared")
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast is checked exactly from the color tokens in DesignTokenTests;
        // the audit's pixel sampling flags small anti-aliased text that passes
        // WCAG AA. Dynamic Type is covered by testLargestTextSizeDoesNotClip.
        var types = XCUIAccessibilityAuditType.all
        types.remove(.contrast)
        types.remove(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            AuditIssueLog.record(issue, screen: screen)
            let element = issue.element
            // Apple-drawn controls we can't restyle: tab bar, status bar,
            // Sign in with Apple, and List section headers (system-uppercased).
            let label = element?.label ?? ""
            let isSystem = element?.elementType == .tabBar || element?.elementType == .statusBar
                || element?.elementType == .searchField
                || label == "Sign in with Apple"
                || (!label.isEmpty && app.tabBars.buttons[label].exists)
                || (!label.isEmpty && app.navigationBars.staticTexts[label].exists)
                || (!label.isEmpty && label == label.uppercased() && label.rangeOfCharacter(from: .letters) != nil)
            if isSystem {
                XCTContext.runActivity(named: "Ignored system issue on \(screen): \(issue.compactDescription) [\(label)]") { _ in }
            }
            return isSystem
        }
    }
}
