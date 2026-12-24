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
        app.tabBars.buttons["Collection"].tap()
        makeBinder("Jungle", app)
        makeBinder("Pulls", app)

        let edit = app.buttons["binders.edit"]
        XCTAssertTrue(edit.appears(timeout: 5))
        edit.tap()
        let row = app.buttons["binders.row.Pulls"]
        // Edit mode: a reorder handle and, at the row's leading edge, the red
        // minus. Depending on the iOS build, XCUITest reports the minus as an
        // image or as an unlabelled element, so tap it where it's drawn.
        XCTAssertTrue(app.buttons["Reorder"].appears(timeout: 5), "edit mode is on")
        XCTAssertEqual(edit.label, "Done")
        snapshot(app, "binders-edit")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 32, dy: 0)).tap()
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
        app.fillNewBinder(title)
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
