import XCTest

/// PRD v1.4 K6: folders on the Binders tab, for Pro. Make one, move a binder
/// in, close and open it, find a binder inside by search, delete the folder.
final class BinderFolderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFoldersInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-pro"] + (dark ? ["-dark"] : [])
            app.launch()
            app.tabBars.buttons["Binders"].tap()
            makeBinder("Jungle", app)
            makeBinder("Pulls", app)

            // A new folder from the + menu.
            app.openNewBinderMenu()
            let newFolder = app.buttons["binders.new.folder"]
            XCTAssertTrue(newFolder.appears(timeout: 5))
            newFolder.tapInPlace()
            let name = app.alerts.textFields.firstMatch
            XCTAssertTrue(name.appears(timeout: 5))
            name.typeText("Vintage")
            app.alerts.buttons["Create"].tap()
            let folder = app.buttons["folder.Vintage"]
            XCTAssertTrue(folder.appears(timeout: 5))
            XCTAssertTrue(app.staticTexts["folder.empty.Vintage"].exists)

            // Move Jungle into it from the binder's menu.
            let jungle = app.buttons["binders.row.Jungle"]
            jungle.press(forDuration: 1.0)
            let move = app.buttons["Move to folder"]
            XCTAssertTrue(move.appears(timeout: 5))
            move.tap()
            app.buttons["Vintage"].firstMatch.tap()
            XCTAssertTrue(folder.label.hasSuffix("1 binder"), folder.label)
            XCTAssertFalse(app.staticTexts["folder.empty.Vintage"].exists)
            XCTAssertLessThan(folder.frame.minY, jungle.frame.minY, "Jungle sits under its folder")
            XCTAssertLessThan(jungle.frame.minY, app.buttons["binders.row.Pulls"].frame.minY, "folders come first")
            try audit(app, screen: "Binders with a folder (\(mode))")
            snapshot(app, "folder-open-\(mode)")

            try closeSearchAndDelete(folder, jungle: jungle, app, mode: mode)
            app.terminate()
        }
    }

    /// Close the folder: Jungle hides; search still finds it, folder and all.
    /// Then delete the folder: Jungle stays.
    @MainActor
    private func closeSearchAndDelete(_ folder: XCUIElement, jungle: XCUIElement, _ app: XCUIApplication, mode: String) throws {
        do {
            folder.tap()
            XCTAssertEqual(folder.value as? String, "Closed")
            XCTAssertFalse(jungle.waitForExistence(timeout: 1))
            snapshot(app, "folder-closed-\(mode)")
            let search = app.searchFields.firstMatch
            search.tap()
            search.typeText("Jungle")
            XCTAssertTrue(jungle.appears(timeout: 5), "search looks inside closed folders")
            XCTAssertTrue(folder.exists)
            XCTAssertFalse(app.buttons["binders.row.Pulls"].exists)
            search.buttons["Clear text"].tap()
            XCTAssertFalse(jungle.waitForExistence(timeout: 1), "closed again once the search is cleared")
            folder.tap()
            XCTAssertTrue(jungle.appears(timeout: 5))

            folder.press(forDuration: 1.0)
            app.buttons["Delete folder"].tap()
            let confirm = app.buttons["Delete folder"].firstMatch
            XCTAssertTrue(confirm.appears(timeout: 5))
            confirm.tap()
            XCTAssertFalse(folder.waitForExistence(timeout: 2))
            XCTAssertTrue(jungle.exists, "the binder stays")
        }
    }

    @MainActor
    func testFreeUsersAreNotOfferedFolders() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()
        app.openNewBinderMenu()
        XCTAssertTrue(app.buttons["binders.new.blank"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["binders.new.folder"].exists, "folders are for Pro (PRD v1.4 K6)")
    }

    // MARK: Helpers

    @MainActor
    private func makeBinder(_ title: String, _ app: XCUIApplication) {
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText(title)
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        let back = app.navigationBars.buttons["nav.back"]
        while back.waitForExistence(timeout: 2) { back.tap() }
        XCTAssertTrue(app.buttons["binders.row.\(title)"].appears(timeout: 5))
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
