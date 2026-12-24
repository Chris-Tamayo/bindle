import XCTest

final class LaunchTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchShowsFiveTabs() throws {
        let app = XCUIApplication()
        app.launch()
        // A real first launch shows onboarding over the tabs; skip it.
        let skip = app.buttons["onboarding.skip"]
        if skip.appears(timeout: 3) { skip.tap() }
        for title in ["Discover", "Search", "Collection", "Wishlist", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[title].appears(timeout: 5), "Missing tab \(title)")
        }
        app.tabBars.buttons["Collection"].tap()
        // Root tabs draw their own header (Docs/design/SPEC.md), not a navigation bar.
        let header = app.staticTexts.matching(identifier: "screen.title").matching(NSPredicate(format: "label == 'Collection'"))
        XCTAssertTrue(header.firstMatch.appears(timeout: 5))
    }
}
