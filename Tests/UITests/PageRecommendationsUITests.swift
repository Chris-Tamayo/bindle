import XCTest

/// PRD v1.4 J acceptance: with Eevee, Vaporeon and Jolteon on a page, Add cards
/// recommends the other Eeveelutions as "Same family", and picking three of
/// them adds them to the page as wanted.
final class PageRecommendationsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEeveelutionsCompleteAnEeveePage() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Collection"].tap()
        app.tapNewBlankBinder()
        app.fillNewBinder("Eeveelutions")

        let start = app.buttons["blank.copy"]
        XCTAssertTrue(start.appears(timeout: 5))
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()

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
        app.addPickedCards()

        XCTAssertFalse(app.staticTexts["Complete this page"].exists, "the card bank sits right under the pockets")
        app.buttons["builder.addCard"].tap()
        let flareon = app.buttons["recommended.base2-3"]
        XCTAssertTrue(flareon.appears(timeout: 10), "three cards of a family recommend the rest of it")
        XCTAssertTrue(flareon.label.contains("Same family") || app.staticTexts["Same family · Eevee"].exists, flareon.label)
        XCTAssertFalse(app.buttons["recommended.base2-51"].exists, "a card on the page is never recommended")
        snapshot(app, "page-recommendations")
        for id in ["base2-3", "neo2-1", "neo2-13"] {
            let suggestion = app.buttons["recommended.\(id)"]
            XCTAssertTrue(suggestion.appears(timeout: 5), id)
            suggestion.tap()
        }
        app.addPickedCards()
        for pocket in 3...5 {
            let wanted = NSPredicate(format: "label ENDSWITH %@", "needed, not owned yet")
            let slot = app.descendants(matching: .any).matching(identifier: "slot.\(pocket)").matching(wanted).firstMatch
            XCTAssertTrue(slot.appears(timeout: 5), "added as wanted to the next empty pocket")
        }
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
