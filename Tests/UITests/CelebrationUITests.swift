import XCTest

/// PRD v1.4 K5: when a page reaches 100% owned, one small celebration with an
/// offer to share the page picture. Never twice for the same page.
final class CelebrationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFillingAPageCelebratesOnceAndSharesThePicture() throws {
        for dark in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()
            makeFourPocketPageOfWantedCards(app)
            let celebration = app.staticTexts["celebration.headline"]

            for pocket in 0..<4 {
                XCTAssertFalse(celebration.exists, "nothing until every pocket is owned")
                markOwned(app, pocket: pocket)
            }
            XCTAssertTrue(celebration.appears(timeout: 5), "the page is 4 of 4 owned")
            XCTAssertEqual(celebration.label, "Page complete")
            XCTAssertEqual(app.staticTexts["builder.progress"].label, "4 of 4 owned")
            try audit(app, screen: dark ? "Celebration (dark)" : "Celebration")
            snapshot(app, dark ? "celebration-dark" : "celebration")

            if !dark {
                app.buttons["celebration.share"].tap()
                let sheet = app.descendants(matching: .any).matching(identifier: "ActivityListView").firstMatch
                XCTAssertTrue(sheet.appears(timeout: 15), "share opens the system share sheet")
                let png = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'PNG'")).firstMatch
                XCTAssertTrue(png.appears(timeout: 5), "with the page picture")
                let close = sheet.buttons["Close"]
                if close.exists { close.tap() } else { app.swipeDown(velocity: .fast) }
                XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            }
            app.buttons["celebration.done"].tap()
            XCTAssertTrue(celebration.waitForNonExistence(timeout: 5))

            // Losing a card and getting it back isn't a second moment.
            app.descendants(matching: .any)["slot.0"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Mark wanted"].appears(timeout: 5))
            app.buttons["Mark wanted"].tap()
            markOwned(app, pocket: 0)
            XCTAssertEqual(app.staticTexts["builder.progress"].label, "4 of 4 owned")
            XCTAssertFalse(celebration.appears(timeout: 2), "shown once per page")
            app.terminate()
        }
    }

    // MARK: Helpers

    @MainActor
    private func makeFourPocketPageOfWantedCards(_ app: XCUIApplication) {
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Eevees")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        app.buttons["builder.layout.4"].tap()
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        let picks = [("Snorlax", "base2-11"), ("Vaporeon", "base2-12"), ("Eevee", "base2-51"), ("Flareon", "base2-3")]
        for (name, id) in picks {
            searchField.tap()
            let clear = searchField.buttons["Clear text"]
            if clear.exists { clear.tap() }
            searchField.typeText(name)
            let pick = app.buttons["pick.\(id)"]
            XCTAssertTrue(pick.appears(timeout: 5), name)
            pick.tap()
        }
        XCTAssertEqual(app.staticTexts["picker.count"].label, "4 selected")
        app.buttons["picker.add"].tap()
        if app.buttons["picker.done"].appears(timeout: 2) { app.buttons["picker.done"].tap() }
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0 of 4 owned")
    }

    @MainActor
    private func markOwned(_ app: XCUIApplication, pocket: Int) {
        app.descendants(matching: .any)["slot.\(pocket)"].firstMatch.tap()
        let mark = app.buttons["Mark owned"]
        XCTAssertTrue(mark.appears(timeout: 5))
        mark.tap()
        XCTAssertTrue(mark.waitForNonExistence(timeout: 5))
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
