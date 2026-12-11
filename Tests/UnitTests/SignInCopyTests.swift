import SwiftUI
import XCTest
@testable import Bindle

/// The sign-in terms line: links only when the owner has set their URLs.
final class SignInCopyTests: XCTestCase {
    func testTermsLineLinksWhenURLsExist() {
        let terms = URL(string: "https://example.com/terms")!
        let privacy = URL(string: "https://example.com/privacy")!
        let line = TermsLine.text(terms: terms, privacy: privacy)
        XCTAssertEqual(String(line.characters),
                       "By continuing, you agree to our Terms of Service and have read the Privacy Policy.")
        let links = line.runs.compactMap(\.link)
        XCTAssertEqual(links, [terms, privacy])
    }

    func testTermsLineHasNoLinksWithoutURLs() {
        let line = TermsLine.text(terms: nil, privacy: nil)
        XCTAssertTrue(line.runs.allSatisfy { $0.link == nil })
        XCTAssertEqual(line.runs.filter { $0.underlineStyle != nil }.count, 2, "still reads as the two documents")
    }

    func testAccentIsMidnightAndBabyBlue() {
        XCTAssertEqual(BindleHex.accent, HexPair(light: 0x1E2A5A, dark: 0x89CFF0), "midnight lines, baby blue in dark mode")
        XCTAssertEqual(BindleHex.accentFill, HexPair(light: 0x89CFF0, dark: 0x89CFF0), "baby blue fills")
        XCTAssertNotEqual(BindleHex.accent, BindleHex.ink, "primary buttons stay ink, not accent")
    }
}
