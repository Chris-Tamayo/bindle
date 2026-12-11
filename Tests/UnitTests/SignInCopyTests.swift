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

    /// Black and white, with baby blue only on action buttons (owner, 2026-12-11).
    func testOnlyActionButtonsAreBlue() {
        XCTAssertEqual(BindleHex.accent, BindleHex.ink, "links, progress and selection stay ink")
        XCTAssertEqual(BindleHex.accentFill, HexPair(light: 0x89CFF0, dark: 0x89CFF0), "baby blue action buttons")
        XCTAssertEqual(BindleHex.onAccent.light, BindleHex.ink.light, "black text on baby blue")
    }
}
