import XCTest

/// PRD: about 40% of the feed is personal, pages with cards the user owns,
/// wants, searched, liked or saved. Opening a card counts; such pages say why.
final class FeedPersonalizationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLookedAtCardBringsItsPagesFirstInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing"] + (dark ? ["-dark"] : [])
            app.launch()

            app.tabBars.buttons["Discover"].tap()
            XCTAssertTrue(app.staticTexts["Legendary beasts"].appears(timeout: 5), "nothing personal yet")
            XCTAssertFalse(app.descendants(matching: .any)["feed.forYou"].firstMatch.exists)

            app.tabBars.buttons["Search"].tap()
            let field = app.searchFields.firstMatch
            XCTAssertTrue(field.appears(timeout: 5))
            field.tap()
            field.typeText("Umbreon")
            let result = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.card.'")).firstMatch
            XCTAssertTrue(result.appears(timeout: 5))
            result.tap()
            XCTAssertTrue(app.buttons["cardDetail.add"].appears(timeout: 5))

            app.tabBars.buttons["Discover"].tap()
            // Pull to refresh.
            let top = app.staticTexts["Legendary beasts"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            top.press(forDuration: 0.1, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 400)), withVelocity: .slow,
                      thenHoldForDuration: 0.5)
            let forYou = app.descendants(matching: .any)["feed.forYou"].firstMatch
            XCTAssertTrue(forYou.appears(timeout: 5), "a page with Umbreon is marked for you")
            XCTAssertTrue(app.staticTexts["Eeveelutions"].exists, "and comes first")
            XCTAssertEqual(forYou.label, "For you: cards you collect, want or looked at")
            try audit(app, screen: "Feed for you (\(mode))")
            snapshot(app, "feed-for-you-\(mode)")
            app.terminate()
        }
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Contrast is checked exactly in unit tests (DesignTokenTests), as in AccessibilityAuditTests.
        var types = XCUIAccessibilityAuditType.all
        types.remove(.contrast)
        types.remove(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            let element = issue.element
            let label = element?.label ?? ""
            let isSystem = element?.elementType == .statusBar || element?.elementType == .searchField
                || element?.elementType == .tabBar || (!label.isEmpty && app.tabBars.buttons[label].exists)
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
