import SwiftData
import XCTest
@testable import Bindle

/// Undo and "Undo all changes" on the page screen.
@MainActor
final class PageHistoryTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var store: BinderStore { BinderStore(context: context) }

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    private func page(_ ids: [String], in binder: Binder? = nil) -> Page {
        let page = binder.map { store.addPage(to: $0) } ?? store.createDraftPage()
        edit(page) { grid in
            for (index, id) in ids.enumerated() { grid.setCard(card(id), at: index) }
        }
        return page
    }

    private func edit(_ page: Page, _ change: (inout PageGrid) -> Void) {
        var grid = page.grid
        change(&grid)
        page.grid = grid
        store.persist()
    }

    private func ids(_ page: Page) -> [String] { page.grid.cards.map(\.id) }

    func testUndoTakesBackOneChangeAtATime() {
        let page = page(["a", "b"])
        let history = PageHistory(page)
        XCTAssertFalse(history.canUndo)
        edit(page) { $0.move(from: 0, to: 1) }
        history.record(page)
        history.record(page)
        store.rename(page, to: "Starters")
        history.record(page)

        history.undo(on: page, store: store)
        XCTAssertEqual(page.title, "New page")
        XCTAssertEqual(ids(page), ["b", "a"])
        history.record(page)
        history.undo(on: page, store: store)
        XCTAssertEqual(ids(page), ["a", "b"])
        XCTAssertFalse(history.canUndo, "undoing isn't a change of its own")
    }

    func testUndoAllPutsThePageAndBankBackAndCanBeUndone() {
        let binder = store.createBinder(title: "Pulls")
        let page = page(["a", "b"], in: binder)
        var bank = CardBank()
        bank.add(card("x"))
        bank.add(card("y"))
        page.bank = bank
        let history = PageHistory(page)

        page.placeFromBank("x", into: 0, state: .wanted)
        store.persist()
        history.record(page)
        page.stashInBank(1)
        store.persist()
        history.record(page)
        let edited = (ids(page), page.bank.cards.map(\.id))

        history.undoAll(on: page, store: store)
        XCTAssertEqual(ids(page), ["a", "b"])
        XCTAssertEqual(page.bank.cards.map(\.id), ["x", "y"])
        XCTAssertFalse(history.canUndoAll)
        XCTAssertNotNil(history.toast)

        history.undo(on: page, store: store)
        XCTAssertEqual(ids(page), edited.0)
        XCTAssertEqual(Set(page.bank.cards.map(\.id)), Set(edited.1))
        XCTAssertTrue(history.canUndoAll)
        XCTAssertNil(history.toast)
    }

    func testOwningACardIsntAChangeAndStaysAfterUndo() {
        let page = page(["a", "b"])
        let history = PageHistory(page)
        edit(page) { $0.clear(at: 1) }
        history.record(page)
        edit(page) { $0.markOwned(at: 0) }
        history.record(page)

        history.undo(on: page, store: store)
        XCTAssertEqual(page.grid.slots.prefix(2).map(\.state), [.owned, .wanted])
        XCTAssertFalse(history.canUndo)
    }

    func testUndoDoesntOwnACardAgain() {
        let page = page(["b"])
        edit(page) { $0.setCard(card("a"), at: 1, state: .owned) }
        let history = PageHistory(page)
        edit(page) { $0.clear(at: 1) }
        history.record(page)
        OwnedLibrary(context: context).disown(card("a"))
        history.undo(on: page, store: store)
        XCTAssertEqual(page.grid.slots[1].state, .wanted)
        XCTAssertTrue(OwnedLibrary(context: context).ownedCards().isEmpty)
    }

    func testAStandalonePagesSizeIsUndone() {
        let page = page(["a", "b", "c", "d", "e"])
        let history = PageHistory(page)
        XCTAssertTrue(store.setPageLayout(.pocket4, for: page))
        history.record(page)
        XCTAssertEqual(page.bank.cards.map(\.id), ["e"])
        history.undo(on: page, store: store)
        XCTAssertEqual(page.grid.layout, .pocket9)
        XCTAssertEqual(ids(page), ["a", "b", "c", "d", "e"])
        XCTAssertTrue(page.bank.isEmpty)
    }

    func testABindersNewSizeAndAnotherDevicesCopyStartOver() {
        let binder = store.createBinder(title: "Pulls")
        let page = page(["a", "b"], in: binder)
        let history = PageHistory(page)
        edit(page) { $0.move(from: 0, to: 1) }
        history.record(page)
        _ = store.setPageLayout(.pocket4, for: binder)
        history.record(page)
        XCTAssertFalse(history.canUndo)

        edit(page) { $0.clear(at: 0) }
        history.record(page)
        XCTAssertTrue(history.canUndo)
        edit(page) { $0.setCard(card("z"), at: 3) }
        page.needsSync = false
        history.record(page)
        XCTAssertFalse(history.canUndo)
    }

    func testAnotherChangeEndsTheToast() {
        let page = page(["a"])
        let history = PageHistory(page)
        store.clear(page)
        history.record(page)
        history.offerUndo("Page cleared")
        history.record(page)
        XCTAssertNotNil(history.toast)
        edit(page) { $0.setCard(card("b"), at: 0) }
        history.record(page)
        XCTAssertNil(history.toast)
    }

    func testSwipingAwayAndBackKeepsUndoButNotOtherPagesBankChanges() {
        let binder = store.createBinder(title: "Pulls")
        let first = page(["a"], in: binder), second = page(["b"], in: binder)
        let histories = PageHistories()
        let history = histories.history(for: first)
        edit(first) { $0.move(from: 0, to: 4) }
        history.record(first)
        second.stashInBank(0)
        store.persist()

        histories.history(for: first).resume(first)
        history.undoAll(on: first, store: store)
        XCTAssertEqual(first.grid.slots[0].card?.id, "a")
        XCTAssertEqual(first.bank.cards.map(\.id), ["b"])
    }
}
