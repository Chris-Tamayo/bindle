import XCTest

/// Binders' Edit mode deletes as well as reorders (owner, 2026-12-15), with
/// the same confirmation as the binder's own Delete.
final class BinderEditUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEditModeDeletesABinderAfterConfirming() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Binders"].tap()
        makeBinder("Jungle", app)
        makeBinder("Pulls", app)

        app.buttons["binders.edit"].tap()
        let row = app.buttons["binders.row.Pulls"]
        // Edit mode's red minus controls, one per binder.
        let controls = app.images.matching(identifier: "minus.circle.fill")
        XCTAssertTrue(controls.firstMatch.appears(timeout: 5), "edit mode shows delete controls")
        snapshot(app, "binders-edit")
        let pullsControl = (0..<controls.count).map { controls.element(boundBy: $0) }
            .last { abs($0.frame.midY - row.frame.midY) < row.frame.height / 2 }
        try XCTUnwrap(pullsControl, "Pulls has a delete control").tap()
        let reveal = app.buttons["Delete"]
        XCTAssertTrue(reveal.appears(timeout: 5), "the minus reveals Delete")
        reveal.tap()

        let confirm = app.buttons["Delete binder and 1 page"]
        XCTAssertTrue(confirm.appears(timeout: 5), "asks first")
        XCTAssertTrue(app.staticTexts["All pages in this binder will be deleted. This can't be undone."].exists)
        snapshot(app, "binders-edit-confirm")
        confirm.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "Pulls is gone")
        XCTAssertTrue(app.buttons["binders.row.Jungle"].exists, "the other binder stays")
    }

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

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
