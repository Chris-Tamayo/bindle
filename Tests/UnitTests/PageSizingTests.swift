import SwiftData
import XCTest
@testable import Bindle

/// Page size per binder (owner, 2026-12-15): cards that no longer fit go to
/// the card bank, never dropped.
@MainActor
final class PageSizingTests: XCTestCase {
    private var container: ModelContainer!
    private var store: BinderStore!

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        store = BinderStore(context: container.mainContext)
    }

    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    private func fill(_ page: Page, count: Int, prefix: String = "c") {
        var grid = page.grid
        for index in 0..<count { grid.setCard(card("\(prefix)\(index)"), at: index) }
        page.grid = grid
    }

    func testBinderSizeComesFromItsFirstPage() {
        let binder = store.createBinder(title: "Old", layout: .pocket9)
        XCTAssertEqual(binder.pageLayout, .pocket9, "no pages yet: the binder's own size")
        store.addPage(to: binder, layout: .pocket16)
        store.addPage(to: binder, layout: .pocket4)
        XCTAssertEqual(binder.pageLayout, .pocket16, "a mixed binder takes its first page's size")
        XCTAssertEqual(store.addPage(to: binder).grid.layout, .pocket16, "new pages follow it")
    }

    func testShrinkingABinderMovesOverflowToEachPagesBank() {
        let binder = store.createBinder(title: "Pulls", layout: .pocket9)
        let first = store.addPage(to: binder)
        let second = store.addPage(to: binder)
        fill(first, count: 6)
        fill(second, count: 3, prefix: "s")
        XCTAssertEqual(store.cardsToBank(binder, resizingTo: .pocket4), 2)

        let stuck = store.setPageLayout(.pocket4, for: binder)
        XCTAssertTrue(stuck.isEmpty)
        XCTAssertEqual(binder.defaultLayout, .pocket4)
        XCTAssertEqual(first.grid.layout, .pocket4)
        XCTAssertEqual(second.grid.layout, .pocket4)
        XCTAssertEqual(first.grid.cards.map(\.id), ["c0", "c1", "c2", "c3"])
        XCTAssertEqual(first.bank.cards.map(\.id), ["c4", "c5"], "overflow goes to the bank, in order")
        XCTAssertEqual(second.grid.cards.count, 3, "cards that fit stay")
        XCTAssertEqual(second.bank.cards.map(\.id), ["c4", "c5"], "every page shares the binder's bank")
    }

    func testGrowingKeepsEveryCardInPlace() {
        let binder = store.createBinder(title: "Grow", layout: .pocket4)
        let page = store.addPage(to: binder)
        fill(page, count: 4)
        store.setPageLayout(.pocket16, for: binder)
        XCTAssertEqual(page.grid.layout, .pocket16)
        XCTAssertEqual(page.grid.slots.prefix(4).compactMap(\.card?.id), ["c0", "c1", "c2", "c3"])
        XCTAssertTrue(page.bank.isEmpty)
    }

    func testAFullBankKeepsThePageAtItsOldSize() {
        let binder = store.createBinder(title: "Full", layout: .pocket9)
        let page = store.addPage(to: binder)
        fill(page, count: 9)
        var bank = CardBank()
        for index in 0..<CardBank.limit { bank.add(card("b\(index)")) }
        page.bank = bank

        let stuck = store.setPageLayout(.pocket4, for: binder)
        XCTAssertEqual(stuck.map(\.id), [page.id], "we say which page didn't change")
        XCTAssertEqual(page.grid.layout, .pocket9)
        XCTAssertEqual(page.grid.cards.count, 9, "no card is lost")
    }

    func testStandalonePageResizesOnItsOwn() {
        let page = store.createDraftPage(title: "Spares", layout: .pocket12)
        fill(page, count: 12)
        XCTAssertTrue(store.setPageLayout(.pocket9, for: page))
        XCTAssertEqual(page.grid.layout, .pocket9)
        XCTAssertEqual(page.grid.cards.count + page.bank.cards.count, 12)
    }

    func testMovingAPageIntoABinderTakesTheBindersSize() {
        let binder = store.createBinder(title: "Big", layout: .pocket16)
        store.addPage(to: binder)
        let draft = store.createDraftPage(layout: .pocket4)
        fill(draft, count: 4)
        store.move(draft, to: binder)
        XCTAssertEqual(draft.grid.layout, .pocket16)
        XCTAssertEqual(draft.grid.cards.count, 4)
    }

    func testWarningSaysCardsMoveToTheBank() {
        var grid = PageGrid(layout: .pocket9)
        for index in 0..<5 { grid.setCard(card("w\(index)"), at: index) }
        XCTAssertEqual(grid.layoutWarning(changingTo: .pocket4),
                       "Card w4 doesn't fit on a 4-pocket page and will move to the card bank.")
    }
}
