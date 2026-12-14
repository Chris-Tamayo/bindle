import XCTest

/// PRD v1.4 M: a binder's cover colour and page background, chosen from
/// "Binder style", shown on the Binders screen, the binder and its pages.
final class BinderStyleUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCoverColourAndPageBackgroundInLightAndDark() throws {
        for dark in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()
            let mode = dark ? "dark" : "light"

            app.tabBars.buttons["Binders"].tap()
            app.tapNewBlankBinder()
            let field = app.alerts.textFields.firstMatch
            XCTAssertTrue(field.appears(timeout: 5))
            field.typeText("Pulls")
            app.alerts.buttons["Create"].tap()
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()

            let style = app.buttons["binder.style"]
            XCTAssertTrue(style.appears(timeout: 5))
            let title = app.staticTexts["binder.title"]
            XCTAssertEqual(title.value as? String ?? "", "", "no cover colour by default")
            style.tap()
            let forest = app.buttons["style.cover.forest"]
            XCTAssertTrue(forest.appears(timeout: 5))
            forest.tap()
            XCTAssertTrue(forest.isSelected)
            let black = app.buttons["style.page.black"]
            if !black.isHittable { app.swipeUp() }
            black.tap()
            XCTAssertTrue(black.isSelected)
            XCTAssertEqual(app.otherElements["style.preview"].label, "Preview: Forest cover, black pages")
            try audit(app, screen: "Binder style (\(mode))")
            snapshot(app, "style-sheet-\(mode)")
            app.buttons["style.done"].tap()

            // The binder's header shows the accent; its pages, the background.
            XCTAssertTrue(title.appears(timeout: 5))
            XCTAssertEqual(title.value as? String, "Forest cover")
            try audit(app, screen: "Binder (\(mode))")
            snapshot(app, "binder-\(mode)")
            app.buttons["page.Page 1"].tap()
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
            try audit(app, screen: "Page on black (\(mode))")
            snapshot(app, "page-black-\(mode)")
            app.navigationBars.buttons.element(boundBy: 0).tap()

            // The Binders screen names the cover for VoiceOver and shows it.
            XCTAssertTrue(app.navigationBars.buttons["nav.back"].appears(timeout: 5))
            app.navigationBars.buttons["nav.back"].tap()
            let row = app.buttons["binders.row.Pulls"]
            XCTAssertTrue(row.appears(timeout: 5))
            XCTAssertEqual(row.value as? String, "Forest cover")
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
