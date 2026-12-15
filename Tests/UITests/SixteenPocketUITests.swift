import XCTest

/// 16-pocket (4x4) pages: in the builder and in whole-page scan.
final class SixteenPocketUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBuilderAndPageScanOfferSixteenPockets() throws {
        for dark in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-scan-fixture"] + (dark ? ["-dark"] : [])
            app.launch()
            app.tabBars.buttons["Binders"].tap()
            app.tapNewBlankBinder()
            let field = app.alerts.textFields.firstMatch
            XCTAssertTrue(field.appears(timeout: 5))
            field.typeText("Big pages")
            app.alerts.buttons["Create"].tap()
            let progress = app.staticTexts["builder.progress"]
            XCTAssertTrue(progress.appears(timeout: 5))

            let sixteen = app.buttons["builder.layout.16"]
            XCTAssertTrue(sixteen.exists, "a fourth size beside 4, 9 and 12")
            sixteen.tap()
            XCTAssertTrue(sixteen.isSelected)
            XCTAssertEqual(progress.label, "0 of 16 owned")
            let last = app.descendants(matching: .any)["slot.15"].firstMatch
            XCTAssertTrue(last.exists)
            XCTAssertFalse(app.descendants(matching: .any)["slot.16"].exists)

            // The last pocket takes a card like any other.
            for _ in 0..<3 where !last.isHittable { app.swipeUp() }
            last.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.appears(timeout: 5))
            search.tap()
            search.typeText("Entei")
            let entei = app.buttons["pick.neo3-6"]
            XCTAssertTrue(entei.appears(timeout: 10))
            entei.tap()
            app.buttons["picker.add"].tap()
            if app.buttons["picker.done"].appears(timeout: 2) { app.buttons["picker.done"].tap() }
            XCTAssertTrue(app.staticTexts["1 needed · 15 open pockets"].appears(timeout: 5))
            try audit(app, screen: dark ? "16-pocket page (dark)" : "16-pocket page")
            snapshot(app, dark ? "sixteen-builder-dark" : "sixteen-builder")

            // Whole-page scan offers 16 too.
            app.tabBars.buttons["Search"].tap()
            app.buttons["search.scan"].tap()
            let wholePage = app.buttons["scan.wholePage"]
            XCTAssertTrue(wholePage.appears(timeout: 5))
            wholePage.tap()
            let chip = app.buttons["pageScan.layout.16"]
            XCTAssertTrue(chip.appears(timeout: 5))
            chip.tap()
            XCTAssertTrue(chip.isSelected)
            try audit(app, screen: dark ? "Page scan, 16 (dark)" : "Page scan, 16")
            snapshot(app, dark ? "sixteen-scan-dark" : "sixteen-scan")
            app.terminate()
        }
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast comes from DesignTokenTests (exact), as in AccessibilityAuditTests.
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
