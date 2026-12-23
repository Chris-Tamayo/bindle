import SwiftData
import XCTest
@testable import Bindle

/// Own a card once and it's owned on every page and binder (Chris, 2026-12-23).
@MainActor
final class OwnedLibraryTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var store: BinderStore { BinderStore(context: context) }
    private var library: OwnedLibrary { OwnedLibrary(context: context) }
    private var moves: OwnedMoves { OwnedMoves(context: context) }

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func card(_ id: String, _ variant: String? = nil) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en).printing(variant)
    }

    /// A page with these cards, saved as if by an app from before the list
    /// when `isOld`, or as an edit.
    @discardableResult
    private func page(_ cards: [(CardRef, SlotState)], isOld: Bool = false) throws -> Page {
        let page = Page(title: "P", layout: .pocket9)
        var grid = page.grid
        for (index, item) in cards.enumerated() { grid.setCard(item.0, at: index, state: item.1) }
        page.grid = grid
        context.insert(page)
        if isOld { try context.save() } else { store.persist() }
        return page
    }

    private func states(_ page: Page) -> [SlotState] { page.grid.slots.filter { !$0.isEmpty }.map(\.state) }

    // MARK: One card, every page

    func testAnEditThatOwnsACardOwnsItEverywhere() throws {
        let first = try page([(card("a"), .wanted), (card("b"), .wanted)])
        let edited = first.updatedAt
        first.needsSync = false
        try page([(card("a"), .owned)])
        XCTAssertEqual(states(first), [.owned, .wanted])
        XCTAssertTrue(first.needsSync, "the marks go up")
        XCTAssertEqual(first.updatedAt, edited, "but it isn't an edit of that page")
        let third = try page([(card("a"), .wanted)])
        XCTAssertEqual(states(third), [.owned], "a card you own goes in as owned")
    }

    func testMarkingWantedIsEverywhereWithUndo() throws {
        let pages = try (0..<3).map { _ in try page([(card("a"), .owned)]) }
        library.setCondition(.lightlyPlayed, for: card("a"))
        let move = moves.disown(card("a"))
        XCTAssertEqual(pages.map(states), Array(repeating: [.wanted], count: 3))
        XCTAssertEqual(OwnedMoveFeedback(card: card("a"), move: move).message, "Marked Card a wanted on 3 pages")
        store.rename(pages[0], to: "Renamed")
        XCTAssertTrue(library.ownedCards().isEmpty)
        moves.undo(move)
        XCTAssertEqual(pages.map(states), Array(repeating: [.owned], count: 3))
        XCTAssertEqual(library.entry(for: card("a"))?.condition, .lightlyPlayed, "with its condition")
    }

    func testMarkingOwnedSaysHowManyPagesAndUndoes() throws {
        let pages = try (0..<2).map { _ in try page([(card("a"), .wanted)]) }
        let move = moves.cardsBecameOwned([card("a")])
        XCTAssertEqual(pages.map(states), [[.owned], [.owned]])
        XCTAssertEqual(OwnedMoveFeedback(card: card("a"), move: move).message, "Marked Card a owned on 2 pages")
        moves.undo(move)
        XCTAssertEqual(pages.map(states), [[.wanted], [.wanted]])
    }

    func testDeletingThePageKeepsTheCard() throws {
        let page = try self.page([(card("a"), .owned)])
        store.delete(page)
        XCTAssertTrue(library.owned.covers(card("a")))
        XCTAssertEqual(states(try self.page([(card("a"), .wanted)])), [.owned])
    }

    // MARK: Printings

    func testANamedPrintingCoversAnUnnamedPocketButNotTheOtherWay() throws {
        let theme = try page([(card("a"), .wanted), (card("b"), .owned)])
        let set = try page([(card("a", "holo"), .owned), (card("a", "reverse"), .wanted), (card("b", "holo"), .wanted)])
        XCTAssertEqual(states(theme), [.owned, .owned])
        XCTAssertEqual(states(set), [.owned, .wanted, .wanted])

        moves.undo(OwnedMove(newlyOwned: [card("a", "holo")]))
        XCTAssertEqual(states(set), [.wanted, .wanted, .wanted])
        XCTAssertEqual(states(theme), [.wanted, .owned], "nothing else made it owned")
        library.adoptMarks()
        XCTAssertEqual(states(theme), [.wanted, .owned])
    }

    func testMarkingAnUnnamedPocketWantedMeansEveryPrinting() throws {
        let theme = try page([(card("a"), .wanted)])
        let set = try page([(card("a", "holo"), .owned), (card("a", "reverse"), .owned)])
        let move = moves.disown(card("a"))
        XCTAssertEqual(states(theme) + states(set), [.wanted, .wanted, .wanted])
        moves.undo(move)
        XCTAssertEqual(states(theme) + states(set), [.owned, .owned, .owned])
    }

    // MARK: What was there before the list

    func testOldMarksJoinTheListAndNothingOwnedIsLost() throws {
        let owned = try page([(card("a"), .owned), (card("b"), .wanted)], isOld: true)
        let wanted = try page([(card("a"), .wanted)], isOld: true)
        var bank = owned.bank
        bank.keepOwned(card("c"))
        owned.bank = bank
        context.insert(OwnedCopies(printingKey: "a", quantity: 3, condition: .lightlyPlayed))
        try context.save()

        library.adoptMarks()
        store.persist()
        XCTAssertEqual(states(owned), [.owned, .wanted])
        XCTAssertEqual(states(wanted), [.owned], "owned on one page is owned on both")
        XCTAssertEqual(library.owned.printings, ["a", "c"])
        XCTAssertEqual(library.entry(for: card("a"))?.condition, .lightlyPlayed)
        XCTAssertEqual(try context.fetch(FetchDescriptor<OwnedCopies>()).map(\.quantity), [3], "the old count is kept, unused")

        _ = moves.disown(card("c"))
        library.adoptMarks()
        XCTAssertFalse(library.owned.covers(card("c")), "running it again doesn't bring a card back")
    }

    func testAnOlderStoreOpensAndItsMarksAreAdopted() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("owned-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try ModelContainer(for: Schema([Binder.self, Page.self, SyncTombstone.self, WishlistItem.self]),
                                         configurations: ModelConfiguration(url: url))
            let page = Page(title: "Old")
            var grid = page.grid
            grid.setCard(card("a"), at: 0, state: .owned)
            page.grid = grid
            old.mainContext.insert(page)
            try old.mainContext.save()
        }
        let new = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
            configurations: ModelConfiguration(url: url)
        )
        OwnedLibrary(context: new.mainContext).adoptMarks()
        XCTAssertEqual(OwnedLibrary(context: new.mainContext).owned.printings, ["a"])
        XCTAssertEqual(try new.mainContext.fetch(FetchDescriptor<Page>()).map(\.grid.progress.owned), [1])
    }

    // MARK: Condition

    func testConditionBelongsToTheCardAndLeavesWithIt() throws {
        let page = try self.page([(card("a"), .owned)])
        library.setCondition(.nearMint, for: card("a"))
        XCTAssertEqual(library.entry(for: card("a"))?.condition, .nearMint)
        let binder = store.createBinder(title: "Pulls")
        store.move(page, to: binder)
        XCTAssertEqual(BinderChecklist(binder: binder).rows.map { Array($0.suffix(2)) }, [["Owned", "NM"]])
        _ = moves.disown(card("a"))
        XCTAssertNil(library.entry(for: card("a")))
        library.own([card("a")])
        XCTAssertNil(library.entry(for: card("a"))?.condition)
    }
}
