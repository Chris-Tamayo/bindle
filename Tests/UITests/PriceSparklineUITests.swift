import XCTest

/// PRD v1.1: a price-history sparkline under each price on card detail, with
/// how much it moved, since when, and how often it was sampled.
final class PriceSparklineUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSparklineOnCardDetailInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-fixture-prices"] + (dark ? ["-dark"] : [])
            app.launch()
            app.tabBars.buttons["Search"].tap()
            let searchField = app.searchFields.firstMatch
            XCTAssertTrue(searchField.appears(timeout: 5))
            searchField.tap()
            searchField.typeText("Entei")
            let result = app.buttons["search.card.neo3-6"]
            XCTAssertTrue(result.appears(timeout: 5))
            result.tap()

            // The market price, then its details: every source and printing, each with its history.
            XCTAssertTrue(app.staticTexts["cardDetail.price"].appears(timeout: 5))
            XCTAssertEqual(app.staticTexts["cardDetail.price"].label, "$86")
            app.staticTexts["Details"].tap()
            let sparkline = app.descendants(matching: .any)["price.sparkline"].firstMatch
            XCTAssertTrue(sparkline.appears(timeout: 5))
            // The price block just under the bar, the same every run: a swipe can stop
            // with half a line of the row above showing under the bar.
            scrollToTop(app.staticTexts["Market price"], in: app)
            XCTAssertTrue(sparkline.isHittable)
            XCTAssertEqual(sparkline.label, "Price history, TCGplayer · Holofoil")
            XCTAssertEqual(sparkline.value as? String, "Up 39% since Jul 2026, from $62 to $86")
            XCTAssertEqual(app.staticTexts["price.trend"].label, "Up 39% since Jul 2026")
            XCTAssertTrue(app.staticTexts["Daily for the last 7 days, monthly before that."].exists, "says how it was sampled")
            try audit(app, screen: "Card detail with price history (\(mode))")
            snapshot(app, "card-detail-\(mode)")
            app.terminate()
        }
    }

    @MainActor
    private func scrollToTop(_ element: XCUIElement, in app: XCUIApplication) {
        let barBottom = app.navigationBars.firstMatch.frame.maxY
        let distance = element.frame.minY - (barBottom + 12)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                    withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    @MainActor
    func testNoSparklineWithoutHistory() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.appears(timeout: 5))
        searchField.tap()
        searchField.typeText("Entei")
        app.buttons["search.card.neo3-6"].tap()
        let none = app.staticTexts["price.none"]
        for _ in 0..<4 where !none.exists { app.swipeUp() }
        XCTAssertTrue(none.appears(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["price.sparkline"].firstMatch.exists)
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast is checked exactly in unit tests (DesignTokenTests), as in AccessibilityAuditTests.
        var types = XCUIAccessibilityAuditType.all
        types.remove(.contrast)
        types.remove(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            AuditIssueLog.record(issue, screen: screen)
            let element = issue.element
            let label = element?.label ?? ""
            let isSystem = element?.elementType == .statusBar || element?.elementType == .searchField
                || (!label.isEmpty && app.navigationBars.staticTexts[label].exists)
                || (!label.isEmpty && label == label.uppercased() && label.rangeOfCharacter(from: .letters) != nil)
            if isSystem {
                XCTContext.runActivity(named: "Ignored system issue on \(screen): \(issue.compactDescription) [\(label)]") { _ in }
            }
            return isSystem
        }
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
