import XCTest

extension XCUIElement {
    /// Like `waitForExistence(timeout:)`, but returns at once when the element
    /// is already there. XCTest's own wait first checks only after a second,
    /// which added about a second to every one of the suite's waits.
    @discardableResult
    func appears(timeout: TimeInterval) -> Bool {
        if exists { return true }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            if exists { return true }
        }
        return exists
    }

    /// Taps the element's centre without XCTest's scroll-to-visible step.
    /// On the CI runner's simulator, SwiftUI's header `Menu` fails that step
    /// (kAXErrorCannotComplete) though it sits fully on screen.
    func tapInPlace() {
        coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
}

extension XCUIApplication {
    /// Opens Binders' "+" menu.
    func openNewBinderMenu() {
        let plus = buttons["binders.new"]
        XCTAssertTrue(plus.appears(timeout: 5), "Binders shows its + menu")
        plus.tapInPlace()
    }

    /// Binders' "+" is a menu of Blank binder and Master set binder; this
    /// picks Blank binder (the title alert, or the paywall when at the limit).
    func tapNewBlankBinder() {
        openNewBinderMenu()
        // By identifier: the empty state has a "Blank binder" button too.
        let blank = buttons["binders.new.blank"]
        XCTAssertTrue(blank.appears(timeout: 5), "the + menu offers a blank binder")
        blank.tapInPlace()
    }

    /// Fills the New binder sheet (from `tapNewBlankBinder` or the empty
    /// state): a name and, optionally, the binder's pockets per page.
    func fillNewBinder(_ title: String, pockets: Int? = nil) {
        let field = textFields["newBinder.title"]
        XCTAssertTrue(field.appears(timeout: 5), "New binder asks for a name")
        field.tap()
        field.typeText(title)
        if let pockets {
            let size = buttons["newBinder.size.\(pockets)"]
            XCTAssertTrue(size.exists, "New binder offers \(pockets) pockets per page")
            size.tap()
            XCTAssertTrue(size.isSelected)
        }
        let create = buttons["newBinder.create"]
        XCTAssertTrue(create.appears(timeout: 5))
        create.tap()
    }
}
