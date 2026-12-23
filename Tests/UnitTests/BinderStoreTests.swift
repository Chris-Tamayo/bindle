import SwiftData
import XCTest
@testable import Bindle

@MainActor
final class BinderStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var store: BinderStore!

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        store = BinderStore(context: container.mainContext)
    }

    func testCreateBinderAppendsInOrderWithCleanTitle() {
        let first = store.createBinder(title: "  Eeveelutions  ")
        let second = store.createBinder(title: "   ")
        XCTAssertEqual(first.title, "Eeveelutions")
        XCTAssertEqual(second.title, "Untitled binder")
        XCTAssertLessThan(first.sortOrder, second.sortOrder)
    }

    func testAddPageUsesBinderDefaultLayout() {
        let binder = store.createBinder(title: "Master set", layout: .pocket12)
        let page = store.addPage(to: binder)
        XCTAssertEqual(page.grid.layout, .pocket12)
        XCTAssertEqual(page.title, "Page 1")
        XCTAssertEqual(binder.pages.count, 1)
    }

    func testDuplicateCopiesCardsAndInsertsAfterOriginal() {
        let binder = store.createBinder(title: "B")
        let first = store.addPage(to: binder, title: "Fire")
        let last = store.addPage(to: binder, title: "Water")
        var grid = first.grid
        grid.setCard(CardRef(id: "base1-4", name: "Charizard", setName: "Base Set", number: "4", language: .en), at: 4, state: .owned)
        first.grid = grid

        let copy = store.duplicate(first)
        XCTAssertEqual(copy?.title, "Fire copy")
        XCTAssertEqual(copy?.grid, first.grid)
        XCTAssertEqual(binder.orderedPages.map(\.title), ["Fire", "Fire copy", "Water"])
        XCTAssertGreaterThan(last.sortOrder, copy?.sortOrder ?? .max)
    }

    func testDeletingBinderDeletesItsPages() throws {
        let binder = store.createBinder(title: "B")
        store.addPage(to: binder)
        store.addPage(to: binder)
        try container.mainContext.save()
        store.delete(binder)
        try container.mainContext.save()
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Binder>()), 0)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Page>()), 0)
    }

    func testReorderRewritesSortOrder() {
        let names = ["a", "b", "c"].map { store.createBinder(title: $0) }
        BinderStore.reorder(names, from: IndexSet(integer: 2), to: 0) { $0.sortOrder = $1 }
        XCTAssertEqual(names.sorted { $0.sortOrder < $1.sortOrder }.map(\.title), ["c", "a", "b"])
    }

    func testPageGridPersistsThroughModel() throws {
        let binder = store.createBinder(title: "B")
        let page = store.addPage(to: binder)
        var grid = page.grid
        grid.changeLayout(to: .pocket4)
        grid.setCard(CardRef(id: "x", name: "Entei", setName: "S", number: "1", language: .ja), at: 0)
        page.grid = grid
        try container.mainContext.save()

        let fetched = try container.mainContext.fetch(FetchDescriptor<Page>())
        XCTAssertEqual(fetched.first?.grid, grid)
    }

    func testEditsAreSavedImmediately() {
        let binder = store.createBinder(title: "Saved now")
        store.addPage(to: binder)
        XCTAssertFalse(container.mainContext.hasChanges, "store operations write to disk without waiting for autosave")
        store.rename(binder, to: "Renamed")
        XCTAssertFalse(container.mainContext.hasChanges)
    }
}
