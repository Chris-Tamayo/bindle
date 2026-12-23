import SwiftData
import XCTest
@testable import Bindle

/// The binder as it was before folders, to open an older store with.
enum BeforeFolders {
    @Model
    final class Binder {
        @Attribute(.unique) var id: UUID
        var title: String
        var binderDescription: String
        var defaultLayoutRaw: String
        var languageFocusRaw: String
        var sortOrder: Int
        var createdAt: Date
        var updatedAt: Date
        var archivedAt: Date?
        var needsSync: Bool = true

        init(title: String) {
            id = UUID()
            self.title = title
            binderDescription = ""
            defaultLayoutRaw = PageLayout.default.rawValue
            languageFocusRaw = CardLanguage.en.rawValue
            sortOrder = 0
            createdAt = .now
            updatedAt = .now
        }
    }
}

final class BinderFolderTests: XCTestCase {
    private let first = UUID(), second = UUID()
    private let one = UUID(), two = UUID(), three = UUID(), four = UUID()

    func testLayoutFoldersThenLooseBindersInOrder() {
        let layout = BinderFolderLayout.layout(
            folderIDs: [first, second],
            binders: [(one, nil), (two, second), (three, first), (four, second)],
            isSearching: false
        )
        XCTAssertEqual(layout.folders, [.init(id: first, binderIDs: [three]), .init(id: second, binderIDs: [two, four])])
        XCTAssertEqual(layout.loose, [one])
    }

    func testEmptyFoldersShowUnlessSearching() {
        let binders: [(id: UUID, folderID: UUID?)] = [(one, first)]
        XCTAssertEqual(BinderFolderLayout.layout(folderIDs: [first, second], binders: binders, isSearching: false).folders.count, 2)
        let searching = BinderFolderLayout.layout(folderIDs: [first, second], binders: binders, isSearching: true)
        XCTAssertEqual(searching.folders.map(\.id), [first], "a folder with no match is left out")
    }

    func testABinderInAnUnknownFolderIsLoose() {
        let layout = BinderFolderLayout.layout(folderIDs: [first], binders: [(one, second)], isSearching: false)
        XCTAssertEqual(layout.loose, [one])
        XCTAssertEqual(BinderFolderLayout.countLabel(1), "1 binder")
        XCTAssertEqual(BinderFolderLayout.countLabel(2), "2 binders")
    }

    @MainActor
    func testCreateRenameMoveCollapseAndDeleteKeepsBinders() throws {
        let container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self,
            BinderFolder.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let store = BinderStore(context: context)
        let vintage = store.createFolder(named: "  Vintage ")
        let modern = store.createFolder(named: "")
        XCTAssertEqual(vintage.name, "Vintage")
        XCTAssertEqual(modern.name, "New folder")
        XCTAssertEqual([vintage.sortOrder, modern.sortOrder], [0, 1], "new folders go last")

        let jungle = store.createBinder(title: "Jungle")
        let fossil = store.createBinder(title: "Fossil")
        store.move(jungle, to: vintage)
        store.move(fossil, to: vintage)
        XCTAssertEqual(Set(vintage.binders.map(\.title)), ["Jungle", "Fossil"])
        store.move(fossil, to: nil)
        XCTAssertNil(fossil.folder)

        store.rename(vintage, to: "WOTC")
        XCTAssertEqual(vintage.name, "WOTC")
        store.rename(vintage, to: "  ")
        XCTAssertEqual(vintage.name, "WOTC", "a blank name keeps the old one")
        store.setCollapsed(vintage, true)
        XCTAssertTrue(vintage.isCollapsed)

        store.delete(vintage)
        let folders = try context.fetch(FetchDescriptor<BinderFolder>())
        XCTAssertEqual(folders.map(\.name), ["New folder"])
        let binders = try context.fetch(FetchDescriptor<Binder>(sortBy: [SortDescriptor(\.title)]))
        XCTAssertEqual(binders.map(\.title), ["Fossil", "Jungle"], "deleting a folder keeps its binders")
        XCTAssertNil(binders.last?.folder)
    }

    @MainActor
    func testDeletingABinderLeavesTheFolder() throws {
        let container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, BinderFolder.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let store = BinderStore(context: container.mainContext)
        let folder = store.createFolder(named: "Pulls")
        let binder = store.createBinder(title: "Box 1")
        store.move(binder, to: folder)
        store.delete(binder)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<BinderFolder>()).count, 1)
        XCTAssertTrue(folder.binders.isEmpty)
    }

    /// A store made before folders opens with the current models: binders kept, in no folder.
    @MainActor
    func testAnOlderStoreOpensWithNoFolders() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("folders-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try ModelContainer(for: Schema([BeforeFolders.Binder.self]), configurations: ModelConfiguration(url: url))
            old.mainContext.insert(BeforeFolders.Binder(title: "Pulls"))
            try old.mainContext.save()
        }
        let current = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self, BinderFolder.self,
            configurations: ModelConfiguration(url: url)
        )
        let binders = try current.mainContext.fetch(FetchDescriptor<Binder>())
        XCTAssertEqual(binders.map(\.title), ["Pulls"])
        XCTAssertNil(binders.first?.folder)
        XCTAssertTrue(try current.mainContext.fetch(FetchDescriptor<BinderFolder>()).isEmpty)
    }
}
