import SwiftData
import XCTest
@testable import Bindle

/// PRD v1.4 K3: copies and condition for owned cards, in the Owned library only.
@MainActor
final class OwnedCopiesTests: XCTestCase {
    private let pikachu = CardRef(id: "base1-58", name: "Pikachu", setName: "Base Set", number: "58", language: .en)
    private let charizard = CardRef(id: "base1-4", name: "Charizard", setName: "Base Set", number: "4", language: .en)

    private func page(_ title: String, _ cards: [(CardRef, SlotState)]) -> OwnedCollection.PageInput {
        var grid = PageGrid(layout: .pocket9)
        for (index, item) in cards.enumerated() { grid.setCard(item.0, at: index, state: item.1) }
        return .init(id: UUID(), title: title, binderTitle: "Pulls", grid: grid, updatedAt: .now)
    }

    func testWithoutARecordACardOnTwoPagesIsOneCopyWithNoCondition() {
        let entries = OwnedCollection.entries([
            page("Page 1", [(pikachu, .owned), (charizard, .wanted)]),
            page("Page 2", [(pikachu, .owned)]),
        ])
        XCTAssertEqual(entries.count, 1, "wanted cards aren't owned")
        XCTAssertEqual(entries.first?.copies, 1, "the same card on two pages is one card")
        XCTAssertEqual(entries.first?.places.count, 2)
        XCTAssertNil(entries.first?.condition)
    }

    func testRecordedCopiesCountInTheTotals() {
        let pages = [page("Page 1", [(pikachu, .owned), (charizard, .owned)]), page("Page 2", [(pikachu, .owned)])]
        let records = [
            pikachu.printingKey: CopiesRecord(quantity: 5, condition: .lightlyPlayed),
            charizard.printingKey: CopiesRecord(quantity: 0, condition: .nearMint),
        ]
        let entries = OwnedCollection.entries(pages, records: records)
        let byName = Dictionary(uniqueKeysWithValues: entries.map { ($0.card.name, $0) })
        XCTAssertEqual(byName["Pikachu"]?.copies, 5)
        XCTAssertEqual(byName["Pikachu"]?.condition, .lightlyPlayed)
        XCTAssertEqual(byName["Pikachu"]?.placeSummary.hasPrefix("5 copies (2 in pockets) · Pulls · Page "), true)
        XCTAssertEqual(byName["Charizard"]?.copies, 1, "a pocket is always at least one copy")

        let price = CardPrice(key: pikachu.printingKey, variant: "normal", currency: "USD", marketPrice: 2, updatedAt: .now)
        let prices = [pikachu.printingKey: price]
        let value = OwnedCollection.value(entries, prices: prices)
        XCTAssertEqual(value.amount, 10, "value counts every copy")
        XCTAssertEqual(value.priced, 5)
        XCTAssertEqual(entries.reduce(0) { $0 + $1.copies }, 6, "the Owned header's card count")
    }

    func testCopiesRule() {
        XCTAssertEqual(CopiesRecord.copies(recorded: nil, pockets: 1), 1)
        XCTAssertEqual(CopiesRecord.copies(recorded: 3, pockets: 1), 3)
        XCTAssertEqual(CopiesRecord.copies(recorded: 1, pockets: 2), 1)
        XCTAssertEqual(CopiesRecord.copies(recorded: nil, pockets: 3), 1)
        XCTAssertEqual(CopiesRecord.copies(recorded: 2, pockets: 3), 2, "a count you set stays")
        XCTAssertEqual(CopiesRecord.copies(recorded: nil, pockets: 0), 0)
    }

    func testSavingKeepsOneRecordAndBackToDefaultsRemovesIt() throws {
        let container = try ModelContainer(for: Binder.self, Page.self, OwnedCopies.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let store = OwnedCopiesStore(context: container.mainContext)
        store.save(CopiesRecord(quantity: 3, condition: .nearMint), for: pikachu)
        store.save(CopiesRecord(quantity: 4, condition: .moderatelyPlayed), for: pikachu)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<OwnedCopies>()), 1, "one record per printing")
        XCTAssertEqual(store.record(for: pikachu), CopiesRecord(quantity: 4, condition: .moderatelyPlayed))

        store.save(CopiesRecord(quantity: 1, condition: nil), for: pikachu)
        XCTAssertNil(store.record(for: pikachu), "one copy, no condition: nothing to keep")
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<OwnedCopies>()), 0)

        store.save(CopiesRecord(quantity: 2, condition: nil), for: charizard)
        XCTAssertEqual(store.record(for: charizard)?.quantity, 2, "two of a card is kept even when it's in two pockets")
    }

    /// A store made before `OwnedCopies` existed opens with the new model:
    /// pages are kept and there are no records, so every default applies.
    func testAnOlderStoreOpensWithTheNewModelAndKeepsItsPages() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("owned-copies-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try ModelContainer(for: Binder.self, Page.self, SyncTombstone.self, WishlistItem.self,
                                         configurations: ModelConfiguration(url: url))
            let store = BinderStore(context: old.mainContext)
            let binder = store.createBinder(title: "Pulls")
            let first = store.addPage(to: binder, layout: .pocket9)
            var grid = first.grid
            grid.setCard(pikachu, at: 0, state: .owned)
            first.grid = grid
            try old.mainContext.save()
        }
        let new = try ModelContainer(for: Binder.self, Page.self, SyncTombstone.self, WishlistItem.self, OwnedCopies.self,
                                     configurations: ModelConfiguration(url: url))
        let pages = try new.mainContext.fetch(FetchDescriptor<Page>())
        XCTAssertEqual(pages.flatMap(\.grid.cards).map(\.id), ["base1-58"], "pages survive the new model")
        XCTAssertEqual(try new.mainContext.fetchCount(FetchDescriptor<OwnedCopies>()), 0)
        let entries = OwnedCollection.entries(pages.map(\.ownedInput), records: OwnedCopiesStore(context: new.mainContext).records())
        XCTAssertEqual(entries.first?.copies, 1)
        XCTAssertNil(entries.first?.condition)
    }

    /// The checklist's Quantity adds up to the copies: extras on the first pocket.
    func testChecklistQuantityAndCondition() {
        var first = PageGrid(layout: .pocket4)
        first.setCard(pikachu, at: 0, state: .owned)
        first.setCard(pikachu, at: 1, state: .owned)
        first.setCard(charizard, at: 2, state: .wanted)
        var elsewhere = PageGrid(layout: .pocket4)
        elsewhere.setCard(pikachu, at: 0, state: .owned)
        let records = [pikachu.printingKey: CopiesRecord(quantity: 5, condition: .nearMint)]

        var checklist = BinderChecklist(binderTitle: "Pulls", pages: [.init(title: "Page 1", grid: first)])
        checklist.library = BinderChecklist.library(records: records, grids: [first, elsewhere])
        XCTAssertEqual(checklist.library[pikachu.printingKey]?.extraCopies, 2, "5 copies, 3 pockets across binders")
        XCTAssertEqual(checklist.rows.map { Array($0.suffix(3)) }, [
            ["Owned", "3", "NM"],
            ["Owned", "1", "NM"],
            ["Wanted", "", ""],
        ])
    }

    /// One card shown on two pages isn't two in the checklist either.
    func testChecklistCountsOneCardOnTwoPagesOnce() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(pikachu, at: 0, state: .owned)
        let pages = [BinderChecklist.Page(title: "Page 1", grid: grid), .init(title: "Page 2", grid: grid)]
        var checklist = BinderChecklist(binderTitle: "Pulls", pages: pages)
        XCTAssertEqual(checklist.rows.map { $0[7] }, ["1", ""])
        checklist.library = BinderChecklist.library(
            records: [pikachu.printingKey: CopiesRecord(quantity: 2, condition: nil)], grids: [grid, grid]
        )
        XCTAssertEqual(checklist.rows.map { $0[7] }, ["1", "1"])
    }
}
