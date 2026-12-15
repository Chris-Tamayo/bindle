import XCTest

/// PRD v1.4 J acceptance: Eevee, Vaporeon and Jolteon on a blank page bring
/// up the other Eeveelutions as "Same family" suggestions, and tapping three
/// of them adds them to the page as wanted.
final class CompletePageUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEeveelutionsCompleteAnEeveePage() throws {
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
        XCTAssertTrue(start.appears(timeout: 5))
        let startBarTop = app.buttons["builder.addCard"].frame.minY - 8
        for _ in 0..<3 where start.frame.maxY > startBarTop { app.swipeUp() }
        start.tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        for (name, id) in [("Eevee", "base2-51"), ("Vaporeon", "base2-12"), ("Jolteon", "base2-4")] {
            searchField.tap()
            let clear = searchField.buttons["Clear text"]
            if clear.exists { clear.tap() }
            searchField.typeText(name)
            let pick = app.buttons["pick.\(id)"]
            XCTAssertTrue(pick.appears(timeout: 5), name)
            pick.tap()
        }
        XCTAssertEqual(app.staticTexts["picker.count"].label, "3 selected")
        app.buttons["picker.add"].tap()

        let row = app.descendants(matching: .any)["completePage"]
        XCTAssertTrue(row.appears(timeout: 10), "three cards of a family bring up suggestions")
        let flareon = app.buttons["completePage.base2-3"]
        XCTAssertTrue(flareon.appears(timeout: 5))
        // The row sits under the pockets: scroll it above the docked bar.
        let barTop = app.buttons["builder.addCard"].frame.minY - 8
        for _ in 0..<4 where flareon.frame.maxY > barTop { app.swipeUp() }
        XCTAssertTrue(flareon.label.contains("Same family · Eevee"), flareon.label)
        XCTAssertTrue(app.buttons["completePage.neo2-1"].exists, "Espeon is suggested")
        XCTAssertFalse(app.buttons["completePage.base2-51"].exists, "a card on the page is never suggested")
        snapshot(app, "complete-page")

        for (pocket, id) in [(3, "base2-3"), (4, "neo2-1"), (5, "neo2-13")] {
            let suggestion = app.buttons["completePage.\(id)"]
            if !suggestion.isHittable { row.swipeLeft() }
            XCTAssertTrue(suggestion.appears(timeout: 5), id)
            suggestion.tap()
            let wanted = NSPredicate(format: "label ENDSWITH %@", "needed, not owned yet")
            let slot = app.descendants(matching: .any).matching(identifier: "slot.\(pocket)").matching(wanted).firstMatch
            XCTAssertTrue(slot.appears(timeout: 5), "added as wanted to the next empty pocket")
            XCTAssertTrue(suggestion.waitForNonExistence(timeout: 5), "an added card leaves the suggestions")
        }
        snapshot(app, "complete-page-added")
        dragASuggestionOntoAPocket(app)
    }

    /// A suggestion can also be held and dragged onto a pocket, like a bank card.
    @MainActor
    private func dragASuggestionOntoAPocket(_ app: XCUIApplication) {
        let next = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'completePage.'")).firstMatch
        XCTAssertTrue(next.appears(timeout: 10), "more suggestions after the three")
        let name = String(next.label.prefix { $0 != "," })
        let pocket = app.descendants(matching: .any)["slot.6"].firstMatch
        for _ in 0..<3 where !next.isHittable { app.swipeUp() }
        for _ in 0..<3 where !pocket.isHittable { app.swipeDown() }
        XCTAssertTrue(next.isHittable && pocket.isHittable)
        next.press(forDuration: 0.6, thenDragTo: pocket)
        let placed = NSPredicate(format: "label CONTAINS %@", name)
        wait(for: [expectation(for: placed, evaluatedWith: pocket)], timeout: 5)
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
