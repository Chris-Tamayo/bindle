import XCTest

/// PRD v1.4 K3: copies and condition for an owned card, kept in the Owned
/// library, edited from the pocket's actions and from card detail.
final class OwnedCopiesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCopiesAndConditionFromThePocketShowInOwnedAndCardDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-scan-fixture"]
        app.launch()
        addScannedPikachuToANewBinder(app)

        // The owned pocket's actions: 3 copies, Near Mint.
        app.descendants(matching: .any)["slot.0"].firstMatch.tap()
        let edit = app.buttons["Copies and condition"]
        XCTAssertTrue(edit.appears(timeout: 5))
        edit.tap()
        let stepper = app.steppers["copies.quantity"]
        XCTAssertTrue(stepper.appears(timeout: 5))
        stepper.buttons.element(boundBy: 1).tap()
        stepper.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper.label.contains("3 copies"), "\(stepper.label) / \(stepper.value ?? "")")
        app.buttons["copies.condition.NM"].tap()
        snapshot(app, "copies-sheet")
        app.buttons["copies.save"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5), "back on the page")

        // The Owned view counts every copy and shows the condition.
        // Back out of the page and the binder to the Binders tab.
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
        XCTAssertTrue(entry.label.contains("3 copies (1 in pockets)"), entry.label)
        XCTAssertEqual(app.staticTexts["owned.count"].label, "3 cards")
        snapshot(app, "owned-copies")

        // Card detail's "In your binders" row says so, and edits the same record.
        entry.tap()
        let copies = app.buttons["cardDetail.copies"]
        XCTAssertTrue(copies.appears(timeout: 10))
        XCTAssertTrue(copies.label.contains("You own 3"), copies.label)
        XCTAssertTrue(copies.label.contains("Near Mint"), copies.label)
        snapshot(app, "card-detail-copies")
        let bar = app.buttons["cardDetail.add"]
        for _ in 0..<3 where copies.frame.maxY > bar.frame.minY { app.swipeUp() }
        copies.tap()
        XCTAssertTrue(stepper.appears(timeout: 5))
        XCTAssertTrue(stepper.label.contains("3 copies"), "the sheet opens on the saved record: \(stepper.label)")
        stepper.buttons.element(boundBy: 0).tap()
        app.buttons["copies.condition.none"].tap()
        app.buttons["copies.save"].tap()
        XCTAssertTrue(copies.appears(timeout: 5))
        XCTAssertTrue(copies.label.contains("You own 2"), copies.label)
        XCTAssertFalse(copies.label.contains("Near Mint"), copies.label)
    }

    @MainActor
    private func addScannedPikachuToANewBinder(_ app: XCUIApplication) {
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Pulls")
        app.alerts.buttons["Create"].tap()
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
        app.tabBars.buttons["Binders"].tap()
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
