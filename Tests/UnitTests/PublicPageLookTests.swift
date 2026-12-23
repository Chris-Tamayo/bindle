import XCTest
@testable import Bindle

final class PublicPageLookTests: XCTestCase {
    private func card(_ id: String, variant: String? = nil) -> CardRef {
        CardRef(id: id, name: id, setName: "Base Set", number: "1", language: .en, variant: variant)
    }

    /// The creator owns "a"; the viewer owns "b".
    private var creatorsPage: PageGrid {
        PageGrid(layout: .pocket4, slots: [
            Slot(card: card("a"), state: .owned), Slot(card: card("b"), state: .wanted), .empty
        ])
    }

    func testCreatorsOwnedCardsAreNotTheViewers() {
        let look = PublicPageLook(highlightsOwned: true, ownedIDs: ["b"])
        XCTAssertEqual(look.grid(creatorsPage).slots.map(\.state), [.wanted, .owned, .empty, .empty])
        XCTAssertEqual(look.ownedLabel(creatorsPage), "You own 1 of 2")
    }

    func testKeepsCardsInTheirPockets() {
        let look = PublicPageLook(highlightsOwned: true, ownedIDs: ["b"])
        XCTAssertEqual(look.grid(creatorsPage).slots.map { $0.card?.id }, ["a", "b", nil, nil])
        XCTAssertEqual(look.grid(creatorsPage).layout, .pocket4)
    }

    func testNoCountWhileExploringWithoutTheHighlight() {
        XCTAssertNil(PublicPageLook().ownedLabel(creatorsPage))
        XCTAssertFalse(PublicPageLook().highlightsOwned, "full color is the default")
    }

    func testViewerOwnsOnlyCardsMarkedOwnedInAnyPrinting() {
        let mine = PageGrid(layout: .pocket4, slots: [
            Slot(card: card("a", variant: "holo"), state: .owned), Slot(card: card("c"), state: .wanted)
        ])
        XCTAssertEqual(PublicPageLook.ownedIDs(in: [mine, PageGrid()]), ["a"])
    }
}
