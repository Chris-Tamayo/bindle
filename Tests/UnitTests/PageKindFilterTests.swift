import XCTest
@testable import Bindle

/// Binders / Master sets / All on Wishlist (Chris, 2026-12-24).
final class PageKindFilterTests: XCTestCase {
    private func grid(_ id: String) -> PageGrid {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(CardRef(id: id, name: id, setName: "Jungle", number: "1", language: .en), at: 0)
        return grid
    }

    func testAWishlistCardOnNoPageCountsAsCreated() {
        let pages = [false, true].map { isSet in
            WishlistPage(id: UUID(), title: "P", binderTitle: "B", grid: grid(isSet ? "set" : "mine"), updatedAt: .now, isSetPage: isSet)
        }
        let loose = WishlistStandalone(
            id: UUID(), card: CardRef(id: "loose", name: "loose", setName: "Jungle", number: "2", language: .en), createdAt: .now
        )
        let entries = Wishlist.entries(pages: pages, items: [loose])
        func ids(_ kind: PageKindFilter) -> [String] {
            entries.filter { kind.includes(isSetPage: $0.isSetPage) }.map(\.card.id).sorted()
        }
        XCTAssertEqual(ids(.created), ["loose", "mine"])
        XCTAssertEqual(ids(.masterSets), ["set"])
        XCTAssertEqual(ids(.all), ["loose", "mine", "set"])

        let shown = entries.filter { !$0.isSetPage }
        XCTAssertEqual(Wishlist.hiddenCount(showing: shown, of: entries), 1)
        XCTAssertEqual(Wishlist.hiddenCount(showing: entries, of: entries), 0)
    }

    func testTitlesInTheSortMenu() {
        XCTAssertEqual(PageKindFilter.allCases.map(\.title), ["Binders", "Master sets", "All"])
    }

    func testNoFilterWithOnlyOneKind() {
        XCTAssertTrue(PageKindFilter.isNeeded(hasCreated: true, hasSetPages: true))
        XCTAssertFalse(PageKindFilter.isNeeded(hasCreated: false, hasSetPages: true))
        XCTAssertFalse(PageKindFilter.isNeeded(hasCreated: true, hasSetPages: false))
    }
}
