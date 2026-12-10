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

    func testAccentIsInk() {
        XCTAssertEqual(BindleHex.accent, BindleHex.ink, "stark black and white")
    }
}
