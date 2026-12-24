import XCTest

/// Whole-page scan (PRD v1.4 E), with a rendered 9-pocket page fed to
/// "Choose photo" (`-scan-fixture`) so the real splitting and recognition
/// run: a review grid before anything is added, a low-confidence pocket
/// that asks, empty pockets left alone, then saved as owned into a new page
/// and off the wishlist.
final class PageScanUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScanAPageReviewThenSaveAsOwned() throws {
        let app = launch()
        makeBinder(app, title: "Pulls")

        // Base Set Pikachu on the wishlist, to see it move to Owned.
        app.tabBars.buttons["Search"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.appears(timeout: 5))
        search.tap()
        search.typeText("Pikachu 58")
        let result = app.buttons["search.card.base1-58"]
        XCTAssertTrue(result.appears(timeout: 10))
        result.tap()
        app.buttons["cardDetail.wishlist"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        openPageScan(app)
        snapshot(app, "page-scan-camera")
        app.buttons["pageScan.choosePhoto"].tap()

        let summary = app.staticTexts["pageScan.summary"]
        XCTAssertTrue(summary.appears(timeout: 120), "each pocket is read and matched")
        let pikachu = app.buttons["pageScan.pocket.0"]
        XCTAssertEqual(pikachu.label, "Pocket 1, Pikachu")
        XCTAssertEqual(app.buttons["pageScan.pocket.1"].label, "Pocket 2, Charizard")
        XCTAssertEqual(app.descendants(matching: .any)["pageScan.pocket.2"].label, "Pocket 3, Empty")
        let gengar = app.buttons["pageScan.pocket.5"]
        XCTAssertEqual(gengar.label, "Pocket 6, Which card?", "a name with no number asks")
        snapshot(app, "page-scan-review")

        // Nothing added yet; pick the Gengar.
        gengar.tap()
        let alternative = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pocketCheck.alternative.'")).firstMatch
        XCTAssertTrue(alternative.appears(timeout: 10))
        snapshot(app, "page-scan-pocket-check")
        alternative.tap()
        XCTAssertTrue(app.staticTexts["pocketCheck.name"].appears(timeout: 5))
        XCTAssertEqual(app.staticTexts["pocketCheck.name"].label, "Gengar")
        app.buttons["pocketCheck.done"].tap()
        XCTAssertEqual(gengar.label, "Pocket 6, Gengar")

        let save = app.buttons["pageScan.save"]
        XCTAssertEqual(save.label, "Add 5 cards to a page")
        save.tap()
        let newPage = app.buttons["pageScanTo.new.Pulls"]
        XCTAssertTrue(newPage.appears(timeout: 5))
        newPage.tap()

        let saved = app.staticTexts["pageScan.saved"]
        XCTAssertTrue(saved.appears(timeout: 10))
        XCTAssertEqual(saved.label, "Added 5 cards to Page 2")
        XCTAssertTrue(app.staticTexts["toast.message"].appears(timeout: 5), "the wished-for Pikachu moved to Owned")
        snapshot(app, "page-scan-saved")
        app.buttons["pageScan.done"].tap()
        app.buttons["scan.close"].tap()

        app.tabBars.buttons["Wishlist"].tap()
        XCTAssertTrue(app.staticTexts["Your wishlist is empty"].appears(timeout: 5))
    }

    /// "Scan a page" on a blank page fills that page in place.
    @MainActor
    func testScanFillsTheBlankPage() throws {
        let app = launch()
        makeBinder(app, title: "Pulls")
        app.tabBars.buttons["Collection"].tap()
        let scan = app.buttons["blank.scan"]
        XCTAssertTrue(scan.appears(timeout: 5))
        scan.tap()
        XCTAssertTrue(app.buttons["pageScan.choosePhoto"].appears(timeout: 5))
        app.buttons["pageScan.choosePhoto"].tap()
        XCTAssertTrue(app.staticTexts["pageScan.leftEmpty"].appears(timeout: 120))
        app.buttons["pageScan.save"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 10))
        XCTAssertFalse(scan.exists, "the page isn't blank any more")
    }

    @MainActor
    func testPageScanScreensPassAudit() throws {
        for dark in [false, true] {
            let app = launch(dark: dark)
            openPageScan(app)
            try audit(app, screen: dark ? "Page scan camera (dark)" : "Page scan camera")
            app.buttons["pageScan.choosePhoto"].tap()
            XCTAssertTrue(app.staticTexts["pageScan.summary"].appears(timeout: 120))
            try audit(app, screen: dark ? "Page scan review (dark)" : "Page scan review")
            if dark { snapshot(app, "page-scan-review-dark") }
            app.terminate()
        }
    }

    @MainActor
    private func openPageScan(_ app: XCUIApplication) {
        openScan(app)
        let page = app.buttons["scan.wholePage"]
        XCTAssertTrue(page.appears(timeout: 5))
        page.tap()
        XCTAssertTrue(app.buttons["pageScan.choosePhoto"].appears(timeout: 5))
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
        app.tabBars.buttons["Collection"].tap()
        app.tapNewBlankBinder()
        app.fillNewBinder(title)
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
