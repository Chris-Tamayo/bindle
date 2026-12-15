import XCTest

/// The page screen's header: a plain back chevron, the page's own title (tap
/// to rename), and a ••• menu with Share link, Make public, Export image and
/// Binder style. No Publish button and no Arrange.
final class PageMenuUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTitleRenamesThePageAndMenuHoldsPageActions() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Kanto")
        app.alerts.buttons["Create"].tap()

        let title = app.buttons["builder.title"]
        XCTAssertTrue(title.appears(timeout: 5))
        XCTAssertFalse(title.label.contains("Kanto"), "the binder's name isn't repeated: \(title.label)")
        XCTAssertFalse(app.buttons["builder.publish"].exists, "no Publish button in the header")

        // Tap the title to rename; an empty name can't be saved.
        title.tap()
        let rename = app.alerts.textFields["builder.renameField"]
        XCTAssertTrue(rename.appears(timeout: 5))
        rename.tap()
        rename.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
        XCTAssertFalse(app.alerts.buttons["Save"].isEnabled, "an empty name isn't allowed")
        rename.typeText("Starters")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(title.appears(timeout: 5))
        let renamed = NSPredicate(format: "label CONTAINS %@", "Starters")
        wait(for: [expectation(for: renamed, evaluatedWith: title)], timeout: 5)

        // The ••• menu.
        let menu = app.buttons["builder.options"]
        XCTAssertTrue(menu.appears(timeout: 5))
        menu.tapInPlace()
        for item in ["builder.share", "builder.publish", "builder.export", "builder.style"] {
            XCTAssertTrue(app.buttons[item].appears(timeout: 5), "the menu offers \(item)")
        }
        XCTAssertEqual(app.buttons["builder.publish"].label, "Make public")
        snapshot(app, "page-menu")
        app.buttons["builder.style"].tap()
        XCTAssertTrue(app.navigationBars["Binder style"].appears(timeout: 5), "Binder style opens from the page")
        snapshot(app, "page-menu-style")
        app.buttons["style.done"].tap()
        XCTAssertTrue(app.navigationBars["Binder style"].disappears(timeout: 5))

        // Back to the binder: no Arrange button.
        app.buttons["nav.back"].tap()
        XCTAssertTrue(app.buttons["binder.addPage"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["binder.arrange"].exists, "Arrange binder is gone")
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
