import XCTest

/// Share links: a link opens the shared binder or page in the app and saves a
/// copy; the Share buttons on a page and a binder ask a signed-out user to sign in.
final class ShareUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSharedBinderLinkOpensAndSavesACopy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        try openLink("mybinder://s?t=SampleBinder1", in: app)
        let title = app.staticTexts["shared.title"]
        XCTAssertTrue(title.appears(timeout: 5), linkState(app))
        XCTAssertEqual(title.label, "Sample binder")

        app.buttons["shared.save"].tap()
        XCTAssertTrue(app.staticTexts["shared.saved"].appears(timeout: 5))
        app.navigationBars.buttons["Close"].tap()

        app.tabBars.buttons["Binders"].tap()
        XCTAssertTrue(app.staticTexts["Sample binder"].firstMatch.appears(timeout: 5), "the copy is in Binders")
    }

    @MainActor
    func testSharedPageLinkSavesIntoANewBinder() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        try openLink("mybinder://s?t=SamplePage01", in: app)
        XCTAssertTrue(app.staticTexts["shared.title"].appears(timeout: 5), linkState(app))
        app.buttons["shared.save"].tap()

        let field = app.textFields["shared.newBinder"]
        XCTAssertTrue(field.appears(timeout: 5))
        field.tap()
        field.typeText("From a friend")
        app.buttons["shared.createBinder"].tap()
        XCTAssertTrue(app.staticTexts["shared.saved"].appears(timeout: 5))
    }

    @MainActor
    func testUnknownLinkSaysSo() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        try openLink("mybinder://s?t=NoSuchLink1234", in: app)
        XCTAssertTrue(app.staticTexts["This link isn't working"].appears(timeout: 5), linkState(app))
    }

    @MainActor
    func testShareButtonsAskToSignIn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Binders"].tap()
        app.buttons["binders.new"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(timeout: 5))
        field.typeText("Johto")
        app.alerts.buttons["Create"].tap()
        if !app.staticTexts["builder.progress"].appears(timeout: 3), app.alerts.buttons["Create"].exists {
            app.alerts.buttons["Create"].tap()
        }

        XCTAssertTrue(app.buttons["builder.share"].appears(timeout: 5))
        app.buttons["builder.share"].tap()
        XCTAssertTrue(app.staticTexts["Sign in to share"].appears(timeout: 5))
        app.navigationBars.buttons["Close"].tap()

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["binder.share"].appears(timeout: 5))
        app.buttons["binder.share"].tap()
        XCTAssertTrue(app.staticTexts["Sign in to share"].appears(timeout: 5))
    }

    /// Opens a share link in the app. Some simulators first ask "Open in
    /// MyBinder?" for a custom scheme; that alert belongs to SpringBoard.
    @MainActor
    private func openLink(_ string: String, in app: XCUIApplication) throws {
        app.open(try XCTUnwrap(URL(string: string)))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let open = springboard.buttons["Open"]
        if open.appears(timeout: 2) { open.tap() }
        if app.state != .runningForeground { app.activate() }
    }

    /// One line on what is on screen when a link didn't open, so a failure
    /// on CI (where the result bundle isn't at hand) says why.
    @MainActor
    private func linkState(_ app: XCUIApplication) -> String {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alerts = springboard.alerts.allElementsBoundByIndex.map(\.label)
        let alertButtons = springboard.alerts.buttons.allElementsBoundByIndex.map(\.label)
        let texts = app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label)
        return "app state \(app.state.rawValue); SpringBoard alerts \(alerts) buttons \(alertButtons); "
            + "app texts \(texts)"
    }
}
