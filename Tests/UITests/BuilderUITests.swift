import XCTest

/// PRD testing requirement: build a 3x3 page and mark a card owned.
final class BuilderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBuildPageAndMarkOwned() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Legendary beasts")
        app.alerts.buttons["Create"].tap()

        // Lands in the builder for the binder's first (3x3) page.
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0 of 9 owned")

        // "Add card" fills the first empty pocket; tapping a pocket picks that one.
        XCTAssertTrue(app.buttons["builder.addCard"].exists)
        app.descendants(matching: .any)["slot.4"].firstMatch.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["pick.neo3-6"]
        XCTAssertTrue(result.appears(timeout: 5))
        result.tap()
        app.buttons["picker.add"].tap()
        app.buttons["picker.done"].tap()

        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["builder.progress"].label, "0 of 9 owned")

        app.descendants(matching: .any)["slot.4"].firstMatch.tap()
        let markOwned = app.buttons["Mark owned"]
        XCTAssertTrue(markOwned.appears(timeout: 5))
        markOwned.tap()
        // The label updates after the menu closes, so wait for it instead of reading it at once.
        let owned = NSPredicate(format: "label == %@", "1 of 9 owned")
        let progress = app.staticTexts["builder.progress"]
        wait(for: [expectation(for: owned, evaluatedWith: progress)], timeout: 5)
        XCTAssertEqual(progress.label, "1 of 9 owned")

        // Drag and drop: hold the card in pocket 5 and drop it on pocket 1.
        let fifth = app.descendants(matching: .any)["slot.4"].firstMatch
        let first = app.descendants(matching: .any)["slot.0"].firstMatch
        XCTAssertTrue(first.label.hasSuffix("empty"))
        // Both pockets on screen first: XCUITest works out where to press, then
        // scrolls anything off screen into view, so on a short phone the card
        // would move out from under the press.
        for _ in 0..<3 where !first.isHittable { app.swipeDown() }
        XCTAssertTrue(fifth.isHittable && first.isHittable)
        fifth.press(forDuration: 0.6, thenDragTo: first)
        let moved = NSPredicate(format: "label CONTAINS %@", "Entei")
        wait(for: [expectation(for: moved, evaluatedWith: first)], timeout: 5)
        XCTAssertTrue(app.descendants(matching: .any)["slot.4"].firstMatch.label.hasSuffix("empty"))

        // Pockets per page: the one card moves into a free pocket, so no warning is needed.
        app.buttons["builder.layout.4"].tap()
        let fourPocket = NSPredicate(format: "label == %@", "1 of 4 owned")
        wait(for: [expectation(for: fourPocket, evaluatedWith: progress)], timeout: 5)
        XCTAssertTrue(app.buttons["builder.layout.4"].isSelected)
    }

    /// PRD v1.4 I: a blank page offers starting actions; the picker keeps a
    /// multi-card selection across tabs and adds it in one tap, in order.
    @MainActor
    func testBlankPageMultiSelectAcrossTabs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Eeveelutions")
        app.alerts.buttons["Create"].tap()

        let start = app.buttons["blank.search"]
        XCTAssertTrue(start.appears(timeout: 5), "a blank page shows starting actions")
        XCTAssertTrue(app.buttons["blank.owned"].exists)
        XCTAssertTrue(app.buttons["blank.copy"].exists)
        // The start actions sit below the page and the docked bar: scroll to them.
        let barTop = app.buttons["builder.addCard"].frame.minY - 8
        for _ in 0..<3 where start.frame.maxY > barTop { app.swipeUp() }
        start.tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Eevee")
        let eevee = app.buttons["pick.base2-51"]
        XCTAssertTrue(eevee.appears(timeout: 5))
        eevee.tap()
        app.buttons["pick.sv03.5-133"].tap()
        XCTAssertEqual(app.staticTexts["picker.count"].label, "2 selected")

        // Switching tabs keeps the selection.
        app.buttons["picker.source.Owned"].tap()
        // The search text carries over and filters your owned cards (none yet).
        XCTAssertTrue(app.staticTexts["No matches"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["picker.count"].label, "2 selected")
        app.buttons["picker.source.Search"].tap()
        XCTAssertEqual(app.buttons["pick.base2-51"].value as? String, "Selected, 1")

        app.buttons["picker.add"].tap()
        XCTAssertTrue(app.staticTexts["picker.added"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["picker.count"].label, "Tap cards to select", "the picker stays open, selection cleared")
        app.buttons["picker.done"].tap()

        let progress = app.staticTexts["builder.progress"]
        XCTAssertTrue(progress.appears(timeout: 5))
        XCTAssertEqual(progress.label, "0 of 9 owned")
        XCTAssertTrue(app.staticTexts["2 needed · 7 open pockets"].exists)
        XCTAssertFalse(app.buttons["blank.search"].exists, "starting actions leave once the page has cards")
    }

    /// The card bank: add a card you're considering, then drag it into a pocket.
    @MainActor
    func testCardBankDragIntoPocket() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Grass")
        app.alerts.buttons["Create"].tap()

        let add = app.buttons["bank.add"]
        XCTAssertTrue(add.appears(timeout: 5))
        for _ in 0..<3 where !add.isHittable { app.swipeUp() }
        add.tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        let result = app.buttons["pick.neo3-6"]
        XCTAssertTrue(result.appears(timeout: 5))
        result.tap()
        app.buttons["picker.add"].tap()
        app.buttons["picker.done"].tap()

        let banked = app.descendants(matching: .any)["bank.card.neo3-6"].firstMatch
        XCTAssertTrue(banked.appears(timeout: 5))
        // The bottom row's first pocket, the one that fits on screen beside the
        // bank on every phone: XCUITest works out where to press, then scrolls
        // anything off screen into view, which would move the card out from
        // under the press.
        let pocket = app.descendants(matching: .any)["slot.6"].firstMatch
        for _ in 0..<3 where !banked.isHittable { app.swipeUp() }
        for _ in 0..<3 where !pocket.isHittable { app.swipeDown() }
        XCTAssertTrue(banked.isHittable && pocket.isHittable)
        banked.press(forDuration: 0.6, thenDragTo: pocket)

        let moved = NSPredicate(format: "label CONTAINS %@", "Entei")
        wait(for: [expectation(for: moved, evaluatedWith: pocket)], timeout: 5)
        XCTAssertTrue(app.staticTexts["bank.empty"].appears(timeout: 5), "the card left the bank")
    }
}
