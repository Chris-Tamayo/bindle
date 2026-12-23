import SwiftData
import XCTest
@testable import Bindle

/// The card bank belongs to the binder (owner, 2026-12-15); standalone pages
/// keep their own, and older per-page banks move into their binder's.
@MainActor
final class BinderCardBankTests: XCTestCase {
    private var container: ModelContainer!
    private var store: BinderStore { BinderStore(context: container.mainContext) }

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, BinderFolder.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    private func bank(_ ids: [String]) -> CardBank {
        var bank = CardBank()
        for id in ids { bank.add(card(id)) }
        return bank
    }

    func testEveryPageInABinderSharesItsBank() {
        let binder = store.createBinder(title: "Fire")
        let one = store.addPage(to: binder)
        let two = store.addPage(to: binder)
        one.bank = bank(["a"])
        XCTAssertEqual(two.bank.cards.map(\.id), ["a"], "a card banked on one page is on every page")
        XCTAssertNil(one.bankData, "stored on the binder, not the page")
        two.placeFromBank("a", into: 0, state: .wanted)
        XCTAssertTrue(one.bank.isEmpty)
        XCTAssertEqual(two.grid.slots[0].card?.id, "a")
        one.grid = { var grid = one.grid; grid.setCard(card("b"), at: 3); return grid }()
        one.stashInBank(3)
        XCTAssertEqual(two.bank.cards.map(\.id), ["b"])
    }

    func testStandalonePageKeepsItsOwnBank() {
        let draft = store.createDraftPage(title: "Spares")
        draft.bank = bank(["a"])
        XCTAssertEqual(draft.ownBank.cards.map(\.id), ["a"])
        XCTAssertNotNil(draft.bankData)
    }

    func testDraftJoiningABinderBringsItsBank() {
        let binder = store.createBinder(title: "Fire")
        store.addPage(to: binder).bank = bank(["a", "b"])
        let draft = store.createDraftPage(title: "Spares")
        draft.bank = bank(["b", "c"])
        store.move(draft, to: binder)
        XCTAssertEqual(binder.bank.cards.map(\.id), ["a", "b", "c"], "no card twice")
        XCTAssertNil(draft.bankData)
    }

    func testPageMovingToAnotherBinderLeavesItsOldBinderBank() {
        let fire = store.createBinder(title: "Fire")
        let water = store.createBinder(title: "Water")
        let page = store.addPage(to: fire)
        page.bank = bank(["a"])
        store.move(page, to: water)
        XCTAssertEqual(fire.bank.cards.map(\.id), ["a"])
        XCTAssertTrue(water.bank.isEmpty)
    }

    func testShrinkingPagesMovesOverflowToTheBinderBank() {
        let binder = store.createBinder(title: "Fire", layout: .pocket9)
        let page = store.addPage(to: binder)
        // Five cards: four fit on a 4-pocket page, the fifth goes to the bank.
        page.grid = {
            var grid = page.grid
            for (slot, id) in ["a", "b", "c", "d", "last"].enumerated() { grid.setCard(card(id), at: slot) }
            return grid
        }()
        XCTAssertTrue(store.setPageLayout(.pocket4, for: binder).isEmpty)
        XCTAssertEqual(binder.bank.cards.map(\.id), ["last"])
    }

    /// Banks saved on each page (before 2026-12-15) join their binder's, in
    /// page order, once; a standalone page's stays put.
    func testOlderPageBanksMoveIntoTheirBinder() {
        let binder = store.createBinder(title: "Fire")
        let one = store.addPage(to: binder)
        let two = store.addPage(to: binder)
        binder.bank = bank(["kept"])
        one.bankData = bank(["a", "kept"]).data
        two.bankData = bank(["b"]).data
        let draft = store.createDraftPage(title: "Spares")
        draft.bank = bank(["d"])
        store.moveBanksToBinders()
        XCTAssertEqual(Set(binder.bank.cards.map(\.id)), ["kept", "a", "b"])
        XCTAssertEqual(binder.bank.cards.count, 3)
        XCTAssertNil(one.bankData)
        XCTAssertNil(two.bankData)
        XCTAssertEqual(draft.bank.cards.map(\.id), ["d"])
        store.moveBanksToBinders()
        XCTAssertEqual(binder.bank.cards.count, 3, "running again changes nothing")
    }

    func testAbsorbGoesPastTheLimitRatherThanLoseCards() {
        var full = bank((0..<CardBank.limit).map(String.init))
        full.absorb(bank(["extra", "0"]))
        XCTAssertEqual(full.cards.count, CardBank.limit + 1)
        XCTAssertEqual(full.cards.last?.id, "extra")
    }
}
