import XCTest
@testable import Bindle

final class CardSelectionTests: XCTestCase {
    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    func testToggleNumbersInTapOrderAndRenumbersOnRemove() {
        var selection = CardSelection()
        selection.toggle(card("a"), state: .wanted)
        selection.toggle(card("b"), state: .owned)
        selection.toggle(card("c"), state: .wanted)
        XCTAssertEqual(selection.number(of: card("b")), 2)
        selection.toggle(card("a"), state: .wanted)
        XCTAssertNil(selection.number(of: card("a")))
        XCTAssertEqual(selection.number(of: card("b")), 1)
        XCTAssertEqual(selection.number(of: card("c")), 2)
        XCTAssertEqual(selection.addLabel, "Add 2 cards")
    }

    func testDefaultStatePerSource() {
        let owned: Set<String> = ["a"]
        XCTAssertEqual(PickerSource.owned.defaultState(for: card("z"), ownedIDs: owned), .owned)
        XCTAssertEqual(PickerSource.wishlist.defaultState(for: card("a"), ownedIDs: owned), .wanted)
        XCTAssertEqual(PickerSource.search.defaultState(for: card("a"), ownedIDs: owned), .owned)
        XCTAssertEqual(PickerSource.search.defaultState(for: card("b"), ownedIDs: owned), .wanted)
    }

    /// Acceptance I: 5 owned + 4 searched fill a blank 9-pocket page in order.
    func testFillBlankPageInSelectionOrder() {
        var selection = CardSelection()
        for id in ["o1", "o2", "o3", "o4", "o5"] { selection.toggle(card(id), state: .owned) }
        for id in ["s1", "s2", "s3", "s4"] { selection.toggle(card(id), state: .wanted) }
        var grid = PageGrid(layout: .pocket9)
        let leftover = grid.fill(with: selection.picks)
        XCTAssertTrue(leftover.isEmpty)
        XCTAssertEqual(grid.slots.compactMap(\.card?.id), ["o1", "o2", "o3", "o4", "o5", "s1", "s2", "s3", "s4"])
        XCTAssertEqual(grid.progress.owned, 5)
        XCTAssertEqual(grid.progress.wanted, 4)
    }

    func testFillStartsAtTappedPocketSkipsFilledAndWraps() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("x"), at: 3)
        let picks = ["a", "b", "c"].map { CardSelection.Pick(card: card($0), state: .wanted) }
        let leftover = grid.fill(with: picks, startingAt: 2)
        XCTAssertTrue(leftover.isEmpty)
        XCTAssertEqual(grid.slots.map { $0.card?.id }, ["b", "c", "a", "x"])
    }

    func testFillReturnsWhatDoesNotFit() {
        var grid = PageGrid(layout: .pocket4)
        let picks = (1...6).map { CardSelection.Pick(card: card("\($0)"), state: .wanted) }
        let leftover = grid.fill(with: picks)
        XCTAssertEqual(leftover.map(\.card.id), ["5", "6"])
        XCTAssertEqual(grid.openPocketCount, 0)
    }

    func testOverflowMessage() {
        XCTAssertNil(CardSelection.overflowMessage(selected: 6, openPockets: 6))
        XCTAssertEqual(
            CardSelection.overflowMessage(selected: 9, openPockets: 6),
            "9 selected, 6 empty pockets. Only the first 6 will fit on this page."
        )
        XCTAssertEqual(
            CardSelection.overflowMessage(selected: 2, openPockets: 1),
            "2 selected, 1 empty pocket. Only the first card will fit on this page."
        )
    }

    func testOwnedLibraryIsUniqueNewestPageFirstAndFilterable() {
        var older = PageGrid(layout: .pocket4)
        older.setCard(card("a"), at: 0, state: .owned)
        older.setCard(card("b"), at: 1, state: .wanted)
        var newer = PageGrid(layout: .pocket4)
        newer.setCard(card("c"), at: 0, state: .owned)
        newer.setCard(card("a"), at: 1, state: .owned)
        let pages = [
            WishlistPage(id: UUID(), title: "Old", binderTitle: "B", grid: older, updatedAt: .distantPast),
            WishlistPage(id: UUID(), title: "New", binderTitle: "B", grid: newer, updatedAt: .now),
        ]
        let owned = ["a", "b", "c"].map { OwnedCollection.Owned(card: card($0), changedAt: $0 == "b" ? .distantPast : nil) }
        let entries = OwnedCollection.entries(owned, pages: pages.map {
            .init(id: $0.id, title: $0.title, binderTitle: "B", grid: $0.grid, updatedAt: $0.updatedAt)
        })
        XCTAssertEqual(Set(PickerLibrary.owned(entries).prefix(2).map(\.id)), ["a", "c"], "on the newest page")
        XCTAssertEqual(PickerLibrary.owned(entries).last?.id, "b", "owned longest ago, on no page as owned")
        let named = [
            CardRef(id: "1", name: "Charizard", setName: "Base", number: "4", language: .en),
            CardRef(id: "2", name: "Blastoise", setName: "Base", number: "2", language: .en),
        ]
        XCTAssertEqual(PickerLibrary.filter(named, text: "chari").map(\.id), ["1"])
        XCTAssertEqual(PickerLibrary.filter(named, text: " ").map(\.id), ["1", "2"])
        XCTAssertEqual(PickerLibrary.wishlist(pages: pages, items: []).map(\.id), ["b"])
    }
}
