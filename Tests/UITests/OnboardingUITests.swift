import XCTest

/// First launch: the welcome tour, then continue as guest and build a page
/// with no account and no paywall.
final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTourThenGuestCanBuildAPage() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-onboarding"]
        app.launch()

        let next = app.buttons["onboarding.next"]
        for title in ["Design your pages", "Track master sets", "Copy pages you love"] {
            XCTAssertTrue(app.staticTexts[title].appears(timeout: 5), title)
            XCTAssertTrue(app.buttons["onboarding.skip"].exists, "every screen before sign-in can be skipped")
            next.tap()
        }
        XCTAssertTrue(app.staticTexts["Back up your binders"].appears(timeout: 5))
        let guest = app.buttons["onboarding.guest"]
        XCTAssertEqual(guest.label, "Continue as guest")
        guest.tap()
        let binders = app.tabBars.buttons["Collection"]
        XCTAssertTrue(binders.appears(timeout: 5))
        binders.tap()

        // A guest can create a binder straight away.
        let create = app.buttons["emptyState.action"]
        XCTAssertTrue(create.appears(timeout: 5))
        XCTAssertEqual(create.label, "Blank binder")
        XCTAssertTrue(app.buttons["emptyState.secondaryAction"].exists, "a master set binder is offered too")
        create.tap()
        app.fillNewBinder("Guest binder")
        XCTAssertTrue(app.staticTexts["builder.progress"].appears(timeout: 5))
        XCTAssertFalse(app.staticTexts["Sign in"].exists, "no sign-in wall before building")
    }

    @MainActor
    func testSkipGoesToSignInAndSwipingGoesBack() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-onboarding"]
        app.launch()

        let skip = app.buttons["onboarding.skip"]
        XCTAssertTrue(skip.appears(timeout: 5))
        skip.tap()
        XCTAssertTrue(app.buttons["onboarding.guest"].appears(timeout: 5))
        for title in ["Copy pages you love", "Track master sets", "Design your pages"] {
            app.swipeRight()
            XCTAssertTrue(app.staticTexts[title].appears(timeout: 5), title)
        }
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["Track master sets"].appears(timeout: 5))
        skip.tap()
        XCTAssertTrue(app.buttons["onboarding.guest"].appears(timeout: 5))
        app.buttons["onboarding.guest"].tap()
        XCTAssertTrue(app.tabBars.buttons["Discover"].appears(timeout: 5))
        XCTAssertFalse(app.buttons["onboarding.guest"].exists)
    }
}
