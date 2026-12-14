import XCTest

/// Binders tab › Owned: every card you own in one list, like the Wishlist's
/// all-cards view, with search, and each card opens to where it lives.
final class OwnedUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOwnedListsScannedCardAndOpensWhereItLives() throws {
        for dark in [false, true] {
            let app = launch(dark: dark)
            makeBinder(app, title: "Pulls")
            // A card in hand, added as owned (the scan flow's fixture photo).
            openScan(app)
            app.buttons["scan.choosePhoto"].tap()
            XCTAssertTrue(app.buttons["scanReview.addToPage"].appears(timeout: 30))
            app.buttons["scanReview.addToPage"].tap()
            XCTAssertTrue(app.buttons["addToPage.Page 1"].appears(timeout: 5))
            app.buttons["addToPage.Page 1"].tap()
            XCTAssertTrue(app.staticTexts["scan.hint"].appears(timeout: 5))
            app.buttons["scan.close"].tap()

            // Back out of the builder and the binder to the Binders tab.
            app.tabBars.buttons["Binders"].tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars.buttons["nav.back"].appears(timeout: 5))
            app.navigationBars.buttons["nav.back"].tap()

            app.buttons["binders.segment.Owned"].tap()
            let entry = app.buttons["owned.entry.Pikachu"]
            XCTAssertTrue(entry.appears(timeout: 5))
            XCTAssertTrue(entry.label.contains("Base Set #58"), entry.label)
            XCTAssertTrue(entry.label.contains("Pulls · Page 1"), "the row says where it lives: \(entry.label)")
            XCTAssertEqual(app.staticTexts["owned.count"].label, "1 card")
            try audit(app, screen: dark ? "Owned (dark)" : "Owned")
            snapshot(app, dark ? "owned-dark" : "owned")

            if !dark {
                // Search shares the tab's bar.
                let search = app.searchFields.firstMatch
                search.tap()
                search.typeText("zzz")
                XCTAssertTrue(app.staticTexts["owned.noMatches"].appears(timeout: 5))
                search.buttons["Clear text"].tap()
                XCTAssertTrue(entry.appears(timeout: 5))
            }

            entry.tap()
            let place = app.buttons["cardDetail.yourPage.Page 1"]
            XCTAssertTrue(place.appears(timeout: 10), "card detail shows where it lives")
            XCTAssertTrue(place.label.contains("Pocket 1"), place.label)
            XCTAssertTrue(place.label.contains("Owned"), place.label)
            if dark { snapshot(app, "owned-card-detail-dark") } else { snapshot(app, "owned-card-detail") }
            // Clear of the sticky Add to page bar before tapping.
            let bar = app.buttons["cardDetail.add"]
            for _ in 0..<3 where place.frame.maxY > bar.frame.minY { app.swipeUp() }
            place.tap()
            XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5), "and opens that page")
            app.terminate()
        }
    }

    // MARK: Helpers

    @MainActor
    private func launch(dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-scan-fixture"] + (dark ? ["-dark"] : [])
        app.launch()
        return app
    }

    @MainActor
    private func makeBinder(_ app: XCUIApplication, title: String) {
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText(title)
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
    }

    @MainActor
    private func openScan(_ app: XCUIApplication) {
        app.tabBars.buttons["Search"].tap()
        let scan = app.buttons["search.scan"]
        XCTAssertTrue(scan.appears(timeout: 5))
        scan.tap()
        XCTAssertTrue(app.buttons["scan.choosePhoto"].appears(timeout: 5))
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
            // The search field is a UISearchTextField, exempt as in AccessibilityAuditTests.
            let isSystem = element?.elementType == .statusBar || element?.elementType == .searchField
                || (!label.isEmpty && app.navigationBars.staticTexts[label].exists)
                || (!label.isEmpty && label == label.uppercased() && label.rangeOfCharacter(from: .letters) != nil)
            if isSystem {
                XCTContext.runActivity(named: "Ignored system issue on \(screen): \(issue.compactDescription) [\(label)]") { _ in }
            }
            return isSystem
        }
    }

    /// Saves a screenshot when SCREENSHOT_DIR is set, and always attaches it.
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
