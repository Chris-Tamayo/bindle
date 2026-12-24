@testable import Bindle
import XCTest

/// Collection tab search: a binder matches its title or any card on its pages.
final class BinderSearchTests: XCTestCase {
    private func card(_ name: String) -> CardRef {
        CardRef(id: name, name: name, setName: "Base Set", number: "1", language: .en)
    }

    func testEmptySearchMatchesEverything() {
        XCTAssertEqual(BinderSearch.match("  ", title: "Kanto", cards: []), BinderSearch.Match(cardNames: []))
    }

    func testCardNamesMatchOncePerName() {
        let cards = [card("Charizard"), card("Pikachu"), card("Charizard ex"), card("Charizard")]
        let match = BinderSearch.match("chari", title: "Fire", cards: cards)
        XCTAssertEqual(match?.cardNames, ["Charizard", "Charizard ex"])
        XCTAssertEqual(match?.summary, "Charizard, Charizard ex")
    }

    func testTitleMatchHasNoSummary() {
        let match = BinderSearch.match("kanto", title: "Kanto Dex", cards: [card("Pikachu")])
        XCTAssertNotNil(match)
        XCTAssertNil(match?.summary)
    }

    func testNoMatch() {
        XCTAssertNil(BinderSearch.match("mew", title: "Fire", cards: [card("Charmander")]))
    }

    func testLongSummaryCounts() {
        let match = BinderSearch.Match(cardNames: ["Eevee", "Eevee ex", "Eevee V"])
        XCTAssertEqual(match.summary, "Eevee and 2 more")
    }
}
