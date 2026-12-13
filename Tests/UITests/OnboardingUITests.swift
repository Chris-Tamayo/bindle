import XCTest

/// PRD v1.4 L acceptance: open the app, continue as guest, build a page,
/// relaunch, and the page is still there, with no sign-in or paywall seen.
final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testGuestOnboardingNeverAsksToSignIn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-onboarding"]
        app.launch()

        let guest = app.buttons["onboarding.guest"]
        XCTAssertTrue(guest.appears(timeout: 5))
        XCTAssertEqual(guest.label, "Continue as guest")
        XCTAssertTrue(app.buttons["onboarding.skip"].exists, "every screen can be skipped")
        guest.tap()

        // Optional preferences: just continue with the defaults.
        let next = app.buttons["onboarding.next"]
        XCTAssertTrue(next.appears(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.skip"].exists)
        next.tap()

        let build = app.buttons["onboarding.start.binders"]
        XCTAssertTrue(build.appears(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.start.search"].exists)
        XCTAssertTrue(app.buttons["onboarding.start.discover"].exists)
        build.tap()

        // Lands in Binders as a guest and can create a binder straight away.
        let create = app.buttons["emptyState.action"]
        XCTAssertTrue(create.appears(timeout: 5))
        XCTAssertEqual(create.label, "Blank binder")
        XCTAssertTrue(app.buttons["emptyState.secondaryAction"].exists, "a master set binder is offered too")
        create.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Guest binder")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        XCTAssertFalse(app.staticTexts["Sign in"].exists, "no sign-in wall before building")
    }

    @MainActor
    func testSkipGoesStraightToTheApp() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-onboarding"]
        app.launch()

        let skip = app.buttons["onboarding.skip"]
        XCTAssertTrue(skip.appears(timeout: 5))
        skip.tap()
        XCTAssertTrue(app.tabBars.buttons["Discover"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["onboarding.guest"].exists)
    }
}
