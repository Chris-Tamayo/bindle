import XCTest

/// PRD v1.4 M: a binder's page background, chosen from "Edit binder" and
/// shown on its pages.
final class BinderStyleUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPageBackgroundInLightAndDark() throws {
        for dark in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()
            let mode = dark ? "dark" : "light"

            app.tabBars.buttons["Collection"].tap()
            app.tapNewBlankBinder()
            app.fillNewBinder("Pulls")
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()

            let style = app.buttons["binder.edit"]
            XCTAssertTrue(style.appears(timeout: 5))
            let title = app.staticTexts["binder.title"]
            style.tap()
            let white = app.buttons["style.page.white"]
            XCTAssertTrue(white.appears(timeout: 5))
            if !white.isHittable { app.swipeUp() }
            white.tap()
            XCTAssertTrue(white.isSelected)
            XCTAssertEqual(app.otherElements["style.preview"].label, "Preview, page background: White")
            try audit(app, screen: "Edit binder (\(mode))")
            snapshot(app, "style-sheet-\(mode)")
            app.buttons["editBinder.done"].tap()

            // The binder's pages show the background.
            XCTAssertTrue(title.appears(timeout: 5))
            try audit(app, screen: "Binder (\(mode))")
            snapshot(app, "binder-\(mode)")
            app.buttons["page.Page 1"].tap()
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
            try audit(app, screen: "Page on white (\(mode))")
            snapshot(app, "page-white-\(mode)")
            app.navigationBars.buttons.element(boundBy: 0).tap()

            // The Collection screen lists it.
            XCTAssertTrue(app.navigationBars.buttons["nav.back"].appears(timeout: 5))
            app.navigationBars.buttons["nav.back"].tap()
            let row = app.buttons["binders.row.Pulls"]
            XCTAssertTrue(row.appears(timeout: 5))
            try audit(app, screen: "Binders (\(mode))")
            snapshot(app, "binders-\(mode)")
            app.terminate()
        }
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
