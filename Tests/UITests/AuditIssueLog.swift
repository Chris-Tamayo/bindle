import XCTest

/// Writes every accessibility audit issue to the test log and as an activity,
/// with the element's type, identifier, label and frame, so a CI failure
/// says exactly what was flagged. Logging only: it decides nothing.
enum AuditIssueLog {
    static func record(_ issue: XCUIAccessibilityAuditIssue, screen: String) {
        let element: String
        if let found = issue.element {
            element = "type \(found.elementType.rawValue), id '\(found.identifier)', label '\(found.label)', frame \(found.frame)"
        } else {
            element = "no element"
        }
        let line = "Audit issue on \(screen): \(issue.compactDescription) — \(issue.detailedDescription) [\(element)]"
        print(line)
        XCTContext.runActivity(named: line) { _ in }
    }
}
