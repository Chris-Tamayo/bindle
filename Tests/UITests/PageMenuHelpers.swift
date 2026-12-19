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
    /// Taps the picker's Add and waits for the picker to close. A tap made
    /// while the sheet is still going away is lost (the back button, the •••
    /// menu), and the page under it can't be scrolled yet.
    func addPickedCards() {
        let add = buttons["picker.add"]
        XCTAssertTrue(add.appears(timeout: 5), "the picker has Add")
        add.tap()
        XCTAssertTrue(add.disappears(timeout: 5), "Add closes the picker")
    }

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
