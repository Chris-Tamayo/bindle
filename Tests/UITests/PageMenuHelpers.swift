import XCTest

extension XCUIElement {
    /// Waits for the element to go away, returning at once when it already has.
    @discardableResult
    func disappears(timeout: TimeInterval) -> Bool {
        if !exists { return true }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            if !exists { return true }
        }
        return !exists
    }
}

extension XCUIApplication {
    /// Opens the page's ••• menu and picks one item, by identifier
    /// (builder.share, builder.publish, builder.export, builder.style).
    func tapPageMenuItem(_ identifier: String) {
        let menu = buttons["builder.options"]
        XCTAssertTrue(menu.appears(timeout: 5), "the page has its ••• menu")
        menu.tapInPlace()
        let item = buttons[identifier]
        XCTAssertTrue(item.appears(timeout: 5), "the ••• menu offers \(identifier)")
        item.tap()
    }
}
