import XCTest

/// PRD v1.4 K3: the condition of an owned card, kept in the Owned
/// library, edited from the pocket's actions and from card detail.
final class OwnedCardUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testConditionFromThePocketShowsInOwnedAndCardDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-scan-fixture"]
        app.launch()
        addScannedPikachuToANewBinder(app)

        // The owned pocket's actions: Near Mint.
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let edit = app.buttons["Condition"]
        XCTAssertTrue(edit.appears(timeout: 5))
        edit.tap()
        let nearMint = app.buttons["owned.condition.NM"]
        XCTAssertTrue(nearMint.appears(timeout: 5))
        nearMint.tap()
        snapshot(app, "condition-sheet")
        app.buttons["owned.save"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5), "back on the page")

        // The Owned view counts the card once and shows the condition.
        // Back out of the page and the binder to the Collection tab.
        let owned = app.buttons["binders.segment.Owned"]
        for _ in 0..<3 where !owned.exists {
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists { back.tap() }
            _ = owned.appears(timeout: 2)
        }
        owned.tap()
        let entry = app.buttons["owned.entry.Pikachu"]
        XCTAssertTrue(entry.appears(timeout: 5))
        XCTAssertTrue(entry.label.contains("NM"), entry.label)
        XCTAssertEqual(app.staticTexts["owned.count"].label, "1 card")
        snapshot(app, "owned-condition")

        // Card detail's "In your binders" row says so, and edits the same record.
        entry.tap()
        let owns = app.buttons["cardDetail.owned"]
        XCTAssertTrue(owns.appears(timeout: 10))
        XCTAssertTrue(owns.label.contains("You own this"), owns.label)
        XCTAssertTrue(owns.label.contains("Near Mint"), owns.label)
        snapshot(app, "card-detail-owned")
        let bar = app.buttons["cardDetail.add"]
        for _ in 0..<3 where owns.frame.maxY > bar.frame.minY { app.swipeUp() }
        owns.tap()
        let none = app.buttons["owned.condition.none"]
        XCTAssertTrue(none.appears(timeout: 5))
        XCTAssertTrue(nearMint.isSelected, "the sheet opens on the saved condition")
        none.tap()
        app.buttons["owned.save"].tap()
        XCTAssertTrue(owns.appears(timeout: 5))
        XCTAssertFalse(owns.label.contains("Near Mint"), owns.label)
    }

    @MainActor
    private func addScannedPikachuToANewBinder(_ app: XCUIApplication) {
        app.tabBars.buttons["Collection"].tap()
        app.tapNewBlankBinder()
        app.fillNewBinder("Pulls")
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        app.tabBars.buttons["Search"].tap()
        let scan = app.buttons["search.scan"]
        XCTAssertTrue(scan.appears(timeout: 5))
        scan.tap()
        XCTAssertTrue(app.buttons["scan.choosePhoto"].appears(timeout: 5))
        app.buttons["scan.choosePhoto"].tap()
        XCTAssertTrue(app.buttons["scanReview.addToPage"].appears(timeout: 30))
        app.buttons["scanReview.addToPage"].tap()
        XCTAssertTrue(app.buttons["addToPage.Page 1"].appears(timeout: 5))
        app.buttons["addToPage.Page 1"].tap()
        XCTAssertTrue(app.staticTexts["scan.hint"].appears(timeout: 5))
        app.buttons["scan.close"].tap()
        app.tabBars.buttons["Collection"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
