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
}
