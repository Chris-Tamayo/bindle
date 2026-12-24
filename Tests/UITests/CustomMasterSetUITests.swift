import XCTest

/// PRD v1.4 B: custom master sets, Pro only. Pick a Pokémon or its family,
/// a language and maybe a run of sets; leave out cards; get a binder in order.
final class CustomMasterSetUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFreeUsersSeeThePaywall() throws {
        let app = launch()
        app.tabBars.buttons["Collection"].tap()
        app.openNewBinderMenu()
        let custom = app.buttons["binders.new.customSet"]
        XCTAssertTrue(custom.appears(timeout: 5))
        custom.tapInPlace()
        let headline = app.staticTexts["paywall.headline"]
        XCTAssertTrue(headline.appears(timeout: 5))
        XCTAssertTrue(headline.label.hasPrefix("Custom master sets are"))
        snapshot(app, "paywall-custom")
        XCTAssertFalse(app.searchFields["customSet.pokemon"].exists)
    }

    @MainActor
    func testEeveeFamilyBinderInLightAndDark() throws {
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let app = launch(["-pro"] + (dark ? ["-dark"] : []))
            openSheet(app)
            let name = app.searchFields["customSet.pokemon"]
            XCTAssertTrue(app.buttons["customSet.language.English"].isSelected, "language is the app's underline tabs")
            name.tap()
            name.typeText("eevee")
            let family = app.switches["customSet.family"]
            XCTAssertTrue(family.appears(timeout: 5), "Eevee has a family")
            family.switches.firstMatch.tap()
            XCTAssertEqual(family.value as? String, "1")
            snapshot(app, "criteria-\(mode)")
            app.buttons["customSet.find"].tap()

            let count = app.staticTexts["customSet.count"]
            XCTAssertTrue(count.appears(timeout: 10))
            XCTAssertTrue(count.label.hasPrefix("9 cards on 1 page"), count.label)
            XCTAssertEqual(app.navigationBars.staticTexts.firstMatch.label, "Eevee family")
            try audit(app, screen: "Custom set cards (\(mode))")
            snapshot(app, "review-\(mode)")
            // The choices again, once the name is no longer being typed (UIKit's
            // clear button shows only while it is).
            app.buttons["Back"].tap()
            XCTAssertTrue(family.appears(timeout: 5))
            try audit(app, screen: "Custom set (\(mode))")
            app.buttons["customSet.find"].tap()
            XCTAssertTrue(count.appears(timeout: 10))

            // Leave one out.
            let firstCard = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'customSet.card.'")).firstMatch
            firstCard.tap()
            XCTAssertFalse(firstCard.isSelected)
            XCTAssertTrue(count.label.hasPrefix("8 cards on 1 page"), count.label)
            app.buttons["customSet.create"].tap()

            let progress = app.staticTexts["masterSet.progress"]
            for _ in 0..<4 where !progress.exists { app.swipeUp() }
            XCTAssertTrue(progress.appears(timeout: 5))
            XCTAssertEqual(progress.label, "0 of 8 · 0%")
            XCTAssertTrue(app.staticTexts["Custom"].exists, "labelled custom, not a tier")
            try audit(app, screen: "Custom set binder (\(mode))")
            snapshot(app, "binder-\(mode)")
            app.terminate()
        }
    }

    @MainActor
    func testRunOfSetsAndNoMatches() throws {
        let app = launch(["-pro"])
        openSheet(app)
        let name = app.searchFields["customSet.pokemon"]
        name.tap()
        name.typeText("Eevee")
        app.switches["customSet.family"].switches.firstMatch.tap()
        pick("Jungle", in: "customSet.from", app)
        pick("Jungle", in: "customSet.to", app)
        app.buttons["customSet.find"].tap()
        let count = app.staticTexts["customSet.count"]
        XCTAssertTrue(count.appears(timeout: 10))
        XCTAssertTrue(count.label.hasPrefix("4 cards on 1 page"), "Jungle's Eevee, Vaporeon, Jolteon and Flareon: \(count.label)")
        snapshot(app, "review-jungle")

        app.buttons["Back"].tap()
        name.tap()
        name.typeText("zzz")
        app.buttons["customSet.find"].tap()
        XCTAssertTrue(app.staticTexts["customSet.noCards"].appears(timeout: 10))
        XCTAssertFalse(app.buttons["customSet.create"].exists)
    }

    // MARK: Helpers

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"] + arguments
        app.launch()
        return app
    }

    @MainActor
    private func openSheet(_ app: XCUIApplication) {
        app.tabBars.buttons["Collection"].tap()
        app.openNewBinderMenu()
        let custom = app.buttons["binders.new.customSet"]
        XCTAssertTrue(custom.appears(timeout: 5))
        custom.tapInPlace()
        XCTAssertTrue(app.searchFields["customSet.pokemon"].appears(timeout: 5))
    }

    @MainActor
    private func pick(_ option: String, in picker: String, _ app: XCUIApplication) {
        let control = app.buttons[picker]
        XCTAssertTrue(control.appears(timeout: 5))
        control.tap()
        let choice = app.buttons[option].firstMatch
        XCTAssertTrue(choice.appears(timeout: 5), "\(option) in \(picker)")
        choice.tap()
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
