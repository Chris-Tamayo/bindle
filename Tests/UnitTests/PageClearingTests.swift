import SwiftData
import XCTest
@testable import Bindle

/// "Clear page": owned cards go to the bank and stay owned.
@MainActor
final class PageClearingTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var store: BinderStore { BinderStore(context: context) }

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func card(_ id: String, variant: String? = nil) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en).printing(variant)
    }

    private func fill(_ page: Page, owned: [CardRef], wanted: [CardRef] = []) {
        var grid = page.grid
        for (index, card) in owned.enumerated() { grid.setCard(card, at: index, state: .owned) }
        for (index, card) in wanted.enumerated() { grid.setCard(card, at: owned.count + index) }
        page.grid = grid
    }

    private func fetched() throws -> [Page] { try context.fetch(FetchDescriptor<Page>()) }

    func testClearingKeepsOwnedCardsInTheCollection() throws {
        let page = store.addPage(to: store.createBinder(title: "Pulls"))
        fill(page, owned: [card("a"), card("b")], wanted: [card("c")])
        page.sourceCreatorUsername = "ash"
        // As the app does after every edit; it's what lists owned cards.
        store.persist()

        store.clear(page)

        XCTAssertTrue(page.grid.cards.isEmpty)
        XCTAssertNil(page.sourceCreatorUsername)
        XCTAssertEqual(page.bank.cards.map(\.id), ["a", "b"], "wanted cards aren't kept")
        XCTAssertEqual(Set(try fetched().ownedCards.map(\.id)), ["a", "b"])
        let library = OwnedLibrary(context: context)
        let entries = OwnedCollection.entries(library.ownedCards().compactMap(OwnedCollection.Owned.init),
                                              pages: try fetched().ownedInputs(library.owned))
        XCTAssertEqual(Set(entries.map(\.card.id)), ["a", "b"])
        XCTAssertEqual(entries.first?.places.first?.label, "Pulls · Card bank")
    }

    func testUndoPutsEverythingBack() throws {
        let page = store.addPage(to: store.createBinder(title: "Pulls"))
        fill(page, owned: [card("a")], wanted: [card("c")])
        page.sourceCreatorUsername = "ash"
        store.persist()
        let before = page.grid
        let history = PageHistory(page)

        store.clear(page)
        history.record(page)
        history.undo(on: page, store: store)

        XCTAssertEqual(page.grid, before)
        XCTAssertTrue(page.bank.isEmpty)
        XCTAssertEqual(page.sourceCreatorUsername, "ash")
        XCTAssertTrue(page.needsSync)
    }

    func testAPageOutsideABinderUsesItsOwnBank() throws {
        let page = store.createDraftPage()
        fill(page, owned: [card("a")])
        store.clear(page)
        XCTAssertEqual(try fetched().ownedCards.map(\.id), ["a"])

        store.move(page, to: store.createBinder(title: "Pulls"))
        XCTAssertEqual(try fetched().ownedCards.map(\.id), ["a"], "still owned once the page joins a binder")
    }

    func testTwoOwnedPrintingsOfACardAreBothKept() throws {
        let page = store.createDraftPage()
        fill(page, owned: [card("a"), card("a", variant: "holofoil")])
        store.clear(page)
        XCTAssertTrue(page.grid.cards.isEmpty)
        XCTAssertEqual(Set(try fetched().ownedCards.map(\.printingKey)), ["a", "a#holofoil"])
    }

    func testSettingAsideShrinkingAndSwappingKeepOwned() throws {
        let page = store.createDraftPage(layout: .pocket9)
        fill(page, owned: (0..<5).map { card("\($0)") })
        page.stashInBank(0)
        XCTAssertEqual(page.bank.ownedCards.map(\.id), ["0"])
        page.placeFromBank("0", into: 1, state: .owned)
        XCTAssertEqual(page.bank.ownedCards.map(\.id), ["1"], "the swapped-out card stays owned")
        page.placeFromBank("1", into: 0, state: .owned)
        XCTAssertTrue(page.bank.ownedCards.isEmpty)
        XCTAssertTrue(page.resize(to: .pocket4))
        XCTAssertEqual(Set(try fetched().ownedCards.map(\.id)), ["0", "1", "2", "3", "4"])
    }

    func testAFullBankSaysWhatItLeftOut() {
        let page = store.createDraftPage()
        fill(page, owned: [card("a")])
        var bank = CardBank()
        XCTAssertEqual(bank.addAll((1..<CardBank.limit).map { card("\($0)") }), 0)
        XCTAssertEqual(bank.addAll([card("1"), card("x"), card("y")]), 1, "one already here, one fits, one left out")
        page.bank = bank
        XCTAssertFalse(page.stashInBank(0))
        XCTAssertEqual(page.grid.cards.map(\.id), ["a"], "stays in its pocket")

        store.clear(page)
        XCTAssertTrue(page.bank.isOwned(card("a")), "clearing never drops an owned card for lack of room")
    }

    func testBanksStoredBeforeOwnedMarksStillOpen() throws {
        var old = CardBank()
        old.add(card("a"))
        let data = try XCTUnwrap(old.data)
        XCTAssertFalse(String(bytes: data, encoding: .utf8)?.contains("ownedKeys") ?? true, "same format as before")
        XCTAssertEqual(CardBank(data: data).cards.map(\.id), ["a"])
        XCTAssertTrue(CardBank(data: data).ownedCards.isEmpty)
    }

    func testMessageSaysWhatHappensToOwnedCards() {
        let page = store.createDraftPage()
        fill(page, owned: [card("a"), card("b")], wanted: [card("c")])
        XCTAssertEqual(page.clearMessage, "Your 2 owned cards go to the card bank and still count as owned. "
            + "The wanted card is removed.")
    }
}
