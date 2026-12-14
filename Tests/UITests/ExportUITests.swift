import XCTest

/// PRD v1.4 D: the share sheet offers a page picture and a binder checklist,
/// without signing in, and each opens the system share sheet.
final class ExportUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPageImageAndBinderChecklistOpenTheShareSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Johto")
        app.alerts.buttons["Create"].tap()
        if !app.staticTexts["builder.progress"].appears(timeout: 3), app.alerts.buttons["Create"].exists {
            app.alerts.buttons["Create"].tap()
        }
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        XCTAssertTrue(app.buttons["pick.neo3-6"].appears(timeout: 5))
        app.buttons["pick.neo3-6"].tap()
        app.buttons["picker.add"].tap()
        if app.buttons["picker.done"].appears(timeout: 2) { app.buttons["picker.done"].tap() }

        // A page: share its picture.
        XCTAssertTrue(app.buttons["builder.share"].appears(timeout: 5))
        app.buttons["builder.share"].tap()
        let image = app.buttons["share.image"]
        XCTAssertTrue(image.appears(timeout: 5), "offered without signing in")
        for _ in 0..<3 where !image.isHittable { app.swipeUp() }
        snapshot(app, "export-page-share")
        image.tap()
        XCTAssertTrue(shareSheet(app).appears(timeout: 15), "the picture opens the system share sheet")
        snapshot(app, "export-page-image")
        closeShareSheet(app)
        app.navigationBars.buttons["Close"].tap()

        // A binder: export its checklist.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["binder.share"].appears(timeout: 5))
        app.buttons["binder.share"].tap()
        let checklist = app.buttons["share.checklist"]
        XCTAssertTrue(checklist.appears(timeout: 5))
        XCTAssertFalse(app.buttons["share.image"].exists, "a binder shares a checklist, not a picture")
        for _ in 0..<3 where !checklist.isHittable { app.swipeUp() }
        checklist.tap()
        XCTAssertTrue(shareSheet(app).appears(timeout: 15), "the checklist opens the system share sheet")
        snapshot(app, "export-checklist")
    }

    /// The system share sheet, by its list of activities.
    @MainActor
    private func shareSheet(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "ActivityListView").firstMatch
    }

    @MainActor
    private func closeShareSheet(_ app: XCUIApplication) {
        let close = shareSheet(app).buttons["Close"]
        if close.exists { close.tap() } else { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(shareSheet(app).waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
