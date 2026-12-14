import XCTest

/// Card scan (PRD v1.4 K1), with a rendered Base Set Pikachu fed to "Choose
/// photo" (`-scan-fixture`) so the real on-device recognition runs: review
/// before adding, add as owned, scan the next card, and a scanned card
/// filling a wanted pocket leaves the wishlist with an Undo.
final class ScanUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScanReviewsThenAddsToPageAsOwned() throws {
        let app = launch()
        makeBinder(app, title: "Pulls")

        openScan(app)
        XCTAssertTrue(app.staticTexts["scan.cameraUnavailable"].appears(timeout: 5), "the simulator has no camera")
        snapshot(app, "scan-camera")
        app.buttons["scan.choosePhoto"].tap()

        let name = app.staticTexts["scanReview.name"]
        XCTAssertTrue(name.appears(timeout: 30), "the photo is read and matched")
        XCTAssertEqual(name.label, "Pikachu")
        XCTAssertEqual(app.staticTexts["scanReview.set"].label, "Base Set · 58 · EN", "the number picks Base Set over 151")
        XCTAssertTrue(app.buttons["scanReview.alternative.sv03.5-025"].exists, "the other Pikachu is offered")
        XCTAssertTrue(app.buttons["scanReview.search"].exists, "search fallback")
        snapshot(app, "scan-review")

        app.buttons["scanReview.addToPage"].tap()
        let page = app.buttons["addToPage.Page 1"]
        XCTAssertTrue(page.appears(timeout: 5))
        page.tap()

        let hint = app.staticTexts["scan.hint"]
        XCTAssertTrue(hint.appears(timeout: 5), "back to the camera for the next card")
        XCTAssertTrue(hint.label.hasPrefix("1 added"))
        app.buttons["scan.close"].tap()

        // It's on the page as owned: the Binders tab is still on Pulls' Page 1.
        app.tabBars.buttons["Binders"].tap()
        let pocket = app.descendants(matching: .any)["slot.0"]
        XCTAssertTrue(pocket.appears(timeout: 5))
        XCTAssertEqual(pocket.label, "Pocket 1, Pikachu, Base Set #58, owned")
    }

    @MainActor
    func testScannedCardFillsWantedPocketAndLeavesWishlist() throws {
        let app = launch()
        makeBinder(app, title: "Kanto")

        // Base Set Pikachu wanted on Page 1 and on the wishlist.
        app.tabBars.buttons["Search"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.appears(timeout: 5))
        search.tap()
        search.typeText("Pikachu 58")
        let result = app.buttons["search.card.base1-58"]
        XCTAssertTrue(result.appears(timeout: 5))
        result.tap()
        app.buttons["cardDetail.add"].tap()
        let page = app.buttons["addToPage.Page 1"]
        XCTAssertTrue(page.appears(timeout: 5))
        page.tap()
        app.buttons["cardDetail.wishlist"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        openScan(app)
        app.buttons["scan.choosePhoto"].tap()
        let markOwned = app.buttons["scanReview.markOwned"]
        XCTAssertTrue(markOwned.appears(timeout: 30), "a wanted pocket is the default, not a duplicate")
        XCTAssertEqual(markOwned.label, "Mark owned on Page 1")
        XCTAssertTrue(app.staticTexts["scanReview.wanted"].exists)
        markOwned.tap()

        let toast = app.staticTexts["toast.message"]
        XCTAssertTrue(toast.appears(timeout: 5), "the toast outlives the review screen going back to the camera")
        XCTAssertEqual(toast.label, "Moved Pikachu to Owned")
        XCTAssertTrue(app.buttons["toast.undo"].exists)
        snapshot(app, "scan-moved-toast")
        app.buttons["scan.close"].tap()

        app.tabBars.buttons["Wishlist"].tap()
        XCTAssertTrue(app.staticTexts["Your wishlist is empty"].appears(timeout: 5),
                      "owned on the page and off the wishlist")
    }

    /// The builder's Add cards sheet: a scanned card joins the selection as owned.
    @MainActor
    func testScanFromBuilderPicker() throws {
        let app = launch()
        makeBinder(app, title: "Builder scan")
        let add = app.buttons["builder.addCard"]
        XCTAssertTrue(add.appears(timeout: 5))
        add.tap()
        let scan = app.buttons["picker.scan"]
        XCTAssertTrue(scan.appears(timeout: 5))
        scan.tap()
        let choose = app.buttons["scan.choosePhoto"]
        XCTAssertTrue(choose.appears(timeout: 5))
        choose.tap()
        let use = app.buttons["scanReview.use"]
        XCTAssertTrue(use.appears(timeout: 30))
        use.tap()
        XCTAssertFalse(app.buttons["scan.close"].appears(timeout: 2), "back in the picker")
        let addButton = app.buttons["picker.add"]
        XCTAssertTrue(addButton.appears(timeout: 5))
        XCTAssertEqual(addButton.label, "Add 1 card", "the scanned card is selected")
    }

    @MainActor
    func testScanScreensPassAudit() throws {
        for dark in [false, true] {
            let app = launch(dark: dark)
            openScan(app)
            XCTAssertTrue(app.buttons["scan.choosePhoto"].appears(timeout: 5))
            try audit(app, screen: dark ? "Scan camera (dark)" : "Scan camera")
            app.buttons["scan.choosePhoto"].tap()
            XCTAssertTrue(app.staticTexts["scanReview.name"].appears(timeout: 30))
            try audit(app, screen: dark ? "Scan review (dark)" : "Scan review")
            if dark { snapshot(app, "scan-review-dark") }
            app.terminate()
        }
    }

    // MARK: Helpers

    @MainActor
    private func launch(dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-scan-fixture"] + (dark ? ["-dark"] : [])
        app.launch()
        return app
    }

    @MainActor
    private func makeBinder(_ app: XCUIApplication, title: String) {
        app.tabBars.buttons["Binders"].tap()
        app.tapNewBlankBinder()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText(title)
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
    }

    @MainActor
    private func openScan(_ app: XCUIApplication) {
        app.tabBars.buttons["Search"].tap()
        let scan = app.buttons["search.scan"]
        XCTAssertTrue(scan.appears(timeout: 5))
        scan.tap()
        XCTAssertTrue(app.buttons["scan.choosePhoto"].appears(timeout: 5))
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast comes from DesignTokenTests (exact), as in AccessibilityAuditTests.
        var types = XCUIAccessibilityAuditType.all
        types.remove(.contrast)
        types.remove(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            AuditIssueLog.record(issue, screen: screen)
            let element = issue.element
            let label = element?.label ?? ""
            let isSystem = element?.elementType == .statusBar
                || (!label.isEmpty && app.navigationBars.staticTexts[label].exists)
                || (!label.isEmpty && label == label.uppercased() && label.rangeOfCharacter(from: .letters) != nil)
            if isSystem {
                XCTContext.runActivity(named: "Ignored system issue on \(screen): \(issue.compactDescription) [\(label)]") { _ in }
            }
            return isSystem
        }
    }

    /// Saves a screenshot when SCREENSHOT_DIR is set, and always attaches it.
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
