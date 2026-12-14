import XCTest

/// PRD v1.4 K2: Arrange previews the new order, applies it by moving cards,
/// and can be undone.
final class ArrangeBinderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testArrangeByNamePreviewsAppliesAndUndoes() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        makeBinderWithFourCards(app)

        let arrange = app.buttons["binder.arrange"]
        XCTAssertTrue(arrange.appears(timeout: 5))
        arrange.tap()
        let preview = app.descendants(matching: .any)["arrange.preview.1"]
        XCTAssertTrue(preview.appears(timeout: 5))
        XCTAssertTrue(app.buttons["arrange.order.Set"].isSelected, "a binder starts in set order")
        XCTAssertEqual(preview.label, "Page 1: Flareon, Snorlax, Vaporeon, Eevee", "Jungle by number: 3, 11, 12, 51")

        app.buttons["arrange.order.Name"].tap()
        XCTAssertEqual(preview.label, "Page 1: Eevee, Flareon, Snorlax, Vaporeon", "the preview follows the order")
        XCTAssertTrue(app.staticTexts["arrange.summary"].label.hasPrefix("Moves 4 of 4 cards"))
        snapshot(app, "arrange-preview")
        app.buttons["arrange.apply"].tap()

        let toast = app.staticTexts["toast.message"]
        XCTAssertTrue(toast.appears(timeout: 5))
        XCTAssertEqual(toast.label, "Arranged by name")
        snapshot(app, "arrange-done")

        // Applied: arranging by name again would move nothing.
        arrange.tap()
        XCTAssertTrue(app.buttons["arrange.order.Name"].appears(timeout: 5))
        app.buttons["arrange.order.Name"].tap()
        XCTAssertEqual(app.buttons["arrange.apply"].label, "Already in this order")
        XCTAssertFalse(app.buttons["arrange.apply"].isEnabled)
        app.buttons["arrange.cancel"].tap()

        // Undo puts every card back.
        if !app.buttons["toast.undo"].exists {
            arrange.tap()
            app.buttons["arrange.order.Set"].tap()
            app.buttons["arrange.apply"].tap()
        }
        XCTAssertTrue(app.buttons["toast.undo"].appears(timeout: 5))
        app.buttons["toast.undo"].tap()
        arrange.tap()
        XCTAssertTrue(app.buttons["arrange.order.Name"].appears(timeout: 5))
        app.buttons["arrange.order.Name"].tap()
        XCTAssertEqual(app.buttons["arrange.apply"].label, "Arrange 4 cards", "after Undo the cards are back where they were")
        app.buttons["arrange.cancel"].tap()
        app.buttons["page.Page 1"].tap()
        let first = app.descendants(matching: .any)["slot.0"].firstMatch
        XCTAssertTrue(first.appears(timeout: 5))
        XCTAssertTrue(first.label.contains("Snorlax"), first.label)
    }

    /// The binder header holds back, design view, share, arrange and add page.
    /// At the largest text size they must all still be there, tappable and apart.
    @MainActor
    func testBinderHeaderFitsItsButtonsAtTheLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        makeBinderWithFourCards(app)

        let ids = ["binder.designView", "binder.share", "binder.arrange", "binder.addPage"]
        let buttons = ids.map { app.buttons[$0] }
        for (id, button) in zip(ids, buttons) {
            XCTAssertTrue(button.appears(timeout: 5), id)
            XCTAssertTrue(button.isHittable, "\(id) can be tapped")
        }
        let frames = buttons.map(\.frame).sorted { $0.minX < $1.minX }
        for (left, right) in zip(frames, frames.dropFirst()) {
            XCTAssertLessThanOrEqual(left.maxX, right.minX + 0.5, "header buttons don't overlap")
        }
        let back = app.navigationBars.buttons.element(boundBy: 0).frame
        XCTAssertLessThanOrEqual(back.maxX, frames[0].minX, "back stays clear of the buttons")
        XCTAssertLessThanOrEqual(frames.last?.maxX ?? 0, app.windows.firstMatch.frame.maxX, "nothing runs off the screen")
        snapshot(app, "arrange-header-xxxl")
        buttons[2].tap()
        XCTAssertTrue(app.buttons["arrange.apply"].appears(timeout: 5), "Arrange opens at this size")
        snapshot(app, "arrange-sheet-xxxl")
    }

    /// A new binder whose first page holds Snorlax, Vaporeon, Eevee and
    /// Flareon in that order; ends on the binder screen.
    @MainActor
    private func makeBinderWithFourCards(_ app: XCUIApplication) {
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Jungle")
        app.alerts.buttons["Create"].tap()
        if !app.staticTexts["builder.progress"].appears(timeout: 3), app.alerts.buttons["Create"].exists {
            app.alerts.buttons["Create"].tap()
        }

        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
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
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
