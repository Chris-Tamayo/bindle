import XCTest
@testable import Bindle

/// My designs / Master sets / All on Pages and Wishlist (Chris, 2026-12-24).
final class PageKindFilterTests: XCTestCase {
    private func grid(_ id: String) -> PageGrid {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(CardRef(id: id, name: id, setName: "Jungle", number: "1", language: .en), at: 0)
        return grid
    }

    func testPagesShowOnlyTheChosenKind() {
        let items = [false, true].map { isSet in
            PageGallery.Item(id: UUID(), title: isSet ? "Set" : "Mine", binderTitle: "B", binderOrder: 0, pageOrder: 0,
                             grid: grid("a"), updatedAt: .now, isSetPage: isSet)
        }
        func titles(_ kind: PageKindFilter) -> [String] {
            PageGallery.apply(items, filter: .init(kind: kind), sort: .binder).map(\.title).sorted()
        }
        XCTAssertEqual(titles(.created), ["Mine"])
        XCTAssertEqual(titles(.masterSets), ["Set"])
        XCTAssertEqual(titles(.all), ["Mine", "Set"])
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
    }

    func testNoFilterWithOnlyOneKind() {
        XCTAssertTrue(PageKindFilter.isNeeded(hasCreated: true, hasSetPages: true))
        XCTAssertFalse(PageKindFilter.isNeeded(hasCreated: false, hasSetPages: true))
        XCTAssertFalse(PageKindFilter.isNeeded(hasCreated: true, hasSetPages: false))
    }
}
