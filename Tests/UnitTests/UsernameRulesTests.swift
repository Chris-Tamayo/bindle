import XCTest
@testable import Bindle

/// Mirrors the username checks in Backend/tests/20_accounts_sync_test.sql.
final class UsernameRulesTests: XCTestCase {
    func testAllowsPeriodsUnderscoresAndThirtyCharacters() {
        for name in ["ash", "ash_k", "ash.k", "a.s.h", "_ash_", "__ash", "ash._k", "123", "Ash.K", " ash.k ",
                     String(repeating: "a", count: 30)] {
            XCTAssertNil(UsernameRules.problem(with: name), name)
        }
    }

    func testRefusesWrongLengthOrCharacters() {
        for name in ["", "ab", String(repeating: "a", count: 31), "ash k", "ash-k", "ash!", "ashé", "ash😀"] {
            XCTAssertEqual(UsernameRules.problem(with: name), "Use 3-30 letters, numbers, periods or underscores.", name)
        }
    }

    func testRefusesMisplacedPeriods() {
        for name in [".ash", "ash.", "ash..k", "..."] {
            XCTAssertEqual(
                UsernameRules.problem(with: name), "A username can't start or end with a period, or have two in a row.", name
            )
        }
    }

    func testNormalizingIgnoresCaseAndSpaces() {
        XCTAssertEqual(UsernameRules.normalized("  Ash.K "), "ash.k")
    }
}
