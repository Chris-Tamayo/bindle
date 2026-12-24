import SwiftData
import XCTest
@testable import Bindle

/// In-memory server for sync tests. Keeps the newest write per id.
final class FakeSyncRemote: SyncRemote, @unchecked Sendable {
    var binders: [UUID: BinderPayload] = [:]
    var pages: [UUID: PagePayload] = [:]
    var deletes: [(SyncTombstone.Kind, UUID)] = []
    var serverTime = Date(timeIntervalSince1970: 2_000_000_000)
    var offline = false
    var pulls = 0
    /// Runs while a binder is uploading.
    var onPush: (@MainActor () -> Void)?
    /// What the account has published. Nil is a server that doesn't say.
    var publicPages: Set<UUID>?
    /// Runs while an answer is on its way down.
    var onPull: (@MainActor () -> Void)?

    func push(_ binder: BinderPayload) async throws -> SyncWriteResult {
        if offline { throw SupabaseError.offline }
        if let existing = binders[binder.id], existing.updatedAt > binder.updatedAt { return .stale }
        binders[binder.id] = binder
        await onPush?()
        return .saved
    }

    func push(_ page: PagePayload) async throws -> SyncWriteResult {
        if offline { throw SupabaseError.offline }
        if let existing = pages[page.id], existing.updatedAt > page.updatedAt { return .stale }
        pages[page.id] = page
        return .saved
    }

    func delete(kind: SyncTombstone.Kind, id: UUID, at date: Date) async throws {
        if offline { throw SupabaseError.offline }
        deletes.append((kind, id))
        switch kind {
        case .binder: binders[id]?.deletedAt = date
        case .page: pages[id]?.deletedAt = date
        }
    }

    func changes(since: Date?) async throws -> ChangeSet {
        if offline { throw SupabaseError.offline }
        pulls += 1
        let answer = ChangeSet(
            binders: Array(binders.values), pages: Array(pages.values),
            publicPages: publicPages.map(Array.init), serverTime: serverTime
        )
        await onPull?()
        return answer
    }

    // Card banks (`CardBankSyncTests`). The rule for who wins is the
    // database's, tested there; this keeps what it's told.
    var bankCards: [UUID: [String: BankUpload.Item]] = [:]
    var bankUploads: [BankUpload] = []
    var bankError: SupabaseError?
    /// False is a server from before card banks.
    var keepsBanks = true
    /// Runs while a bank is uploading.
    var onBankPush: (@MainActor () -> Void)?

    func push(_ bank: BankUpload) async throws -> BankWriteResult {
        if offline { throw SupabaseError.offline }
        if let bankError { throw bankError }
        let binder = binders[bank.bankId], page = pages[bank.bankId]
        guard keepsBanks, binder.map({ $0.deletedAt == nil }) ?? page.map({ $0.deletedAt == nil }) ?? false else { return .gone }
        bankUploads.append(bank)
        for item in bank.cards { bankCards[bank.bankId, default: [:]][item.key] = item }
        await onBankPush?()
        return .saved
    }

    // Wishlist cards (`WishlistSyncTests`): the last upload wins, as in the database.
    var wishlistCards: [String: WishlistUpload.Item] = [:]
    var wishlistUploads: [WishlistUpload] = []
    var wishlistError: SupabaseError?
    /// False is a server from before the list.
    var keepsWishlist = true

    func push(_ cards: WishlistUpload) async throws -> Bool {
        if offline { throw SupabaseError.offline }
        if let wishlistError { throw wishlistError }
        wishlistUploads.append(cards)
        for item in cards.cards { wishlistCards[item.key] = item }
        return true
    }

    func wishlistChanges(since: Date?) async throws -> WishlistChanges? {
        if offline { throw SupabaseError.offline }
        if let wishlistError { throw wishlistError }
        guard keepsWishlist else { return nil }
        return WishlistChanges(
            cards: wishlistCards.values.map { .init(key: $0.key, card: $0.card, wanted: $0.wanted, addedAt: $0.addedAt) },
            serverTime: serverTime
        )
    }

    // The owned list (`OwnedSyncTests`): the later change wins, as in the database.
    var ownedCards: [String: OwnedUpload.Item] = [:]
    var ownedUploads: [OwnedUpload] = []
    var ownedError: SupabaseError?
    /// False is a server from before the owned list.
    var keepsOwned = true

    func push(_ cards: OwnedUpload) async throws -> Bool {
        if offline { throw SupabaseError.offline }
        if let ownedError { throw ownedError }
        ownedUploads.append(cards)
        for item in cards.cards {
            if let kept = ownedCards[item.key],
               kept.editedAt > item.editedAt || (kept.editedAt == item.editedAt && kept.owned) { continue }
            ownedCards[item.key] = item
        }
        return true
    }

    func ownedChanges(since: Date?) async throws -> OwnedChanges? {
        if offline { throw SupabaseError.offline }
        if let ownedError { throw ownedError }
        guard keepsOwned else { return nil }
        return OwnedChanges(cards: ownedCards.values.map {
            .init(key: $0.key, card: $0.card, owned: $0.owned, condition: $0.condition, editedAt: $0.editedAt)
        }, serverTime: serverTime)
    }

    func bankChanges(since: Date?) async throws -> BankChanges? {
        guard keepsBanks else { return nil }
        let cards = bankCards.flatMap { id, items in
            items.values.map {
                BankCard(bankId: id, key: $0.key, card: $0.card, position: $0.position, owned: $0.owned, removed: $0.removed)
            }
        }
        return BankChanges(cards: cards, serverTime: serverTime)
    }
}

@MainActor
final class SyncEngineTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var store: BinderStore { BinderStore(context: context) }
    private var defaults: UserDefaults!
    private let user = UUID()

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        defaults = UserDefaults(suiteName: "SyncEngineTests.\(UUID())")
    }

    private func engine() -> SyncEngine { SyncEngine(defaults: defaults) }

    private func entei() -> CardRef {
        CardRef(id: "neo3-6", name: "Entei", setName: "Neo Revelation", number: "6", language: .en)
    }

    func testNothingSyncsWhenSwitchedOff() async {
        store.createBinder(title: "Local only")
        let remote = FakeSyncRemote()
        let sync = engine()
        sync.setOn(false, for: user)
        await sync.sync(user: user, remote: remote, context: context)
        XCTAssertTrue(remote.binders.isEmpty)
    }

    func testFirstSyncUploadsLocalBindersAndPages() async throws {
        let binder = store.createBinder(title: "Beasts")
        let page = store.addPage(to: binder)
        var grid = page.grid
        grid.setCard(entei(), at: 0, state: .owned)
        page.grid = grid
        page.isSetPage = true

        let remote = FakeSyncRemote()
        let sync = engine()
        await sync.sync(user: user, remote: remote, context: context)

        XCTAssertEqual(sync.status.isSynced, true)
        XCTAssertEqual(remote.binders[binder.id]?.title, "Beasts")
        XCTAssertEqual(remote.pages[page.id]?.isSetPage, true)
        XCTAssertEqual(remote.pages[page.id]?.grid, grid)
        XCTAssertEqual(remote.pages[page.id]?.binderId, binder.id)
        XCTAssertFalse(binder.needsSync)
        XCTAssertFalse(page.needsSync)
    }

    func testPullAddsBindersFromAnotherDevice() async throws {
        let remote = FakeSyncRemote()
        let binderID = UUID()
        let pageID = UUID()
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(entei(), at: 1)
        remote.binders[binderID] = BinderPayload(
            id: binderID, title: "From iPad", description: "", defaultLayout: "pocket4",
            languageFocus: "en", sortOrder: 0, updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        remote.pages[pageID] = PagePayload(
            id: pageID, binderId: binderID, title: "Page 1", description: "", tags: [], sortOrder: 0,
            updatedAt: Date(timeIntervalSince1970: 1_000), grid: grid, isSetPage: true
        )

        await engine().sync(user: user, remote: remote, context: context)

        let binders = try context.fetch(FetchDescriptor<Binder>())
        XCTAssertEqual(binders.map(\.title), ["From iPad"])
        XCTAssertEqual(binders.first?.pages.first?.grid, grid)
        XCTAssertEqual(binders.first?.pages.first?.isSetPage, true)
        XCTAssertEqual(binders.first?.needsSync, false)
    }

    func testUnpushedLocalEditIsNeverOverwritten() throws {
        let binder = store.createBinder(title: "Mine")
        binder.touch(Date(timeIntervalSince1970: 1_000))
        var remoteCopy = binder.payload
        remoteCopy.title = "Theirs"
        remoteCopy.updatedAt = Date(timeIntervalSince1970: 5_000)

        try engine().apply(ChangeSet(binders: [remoteCopy], pages: [], serverTime: .now), context: context)

        XCTAssertEqual(binder.title, "Mine")
        XCTAssertTrue(binder.needsSync)
    }

    func testNewerRemoteWinsOverSyncedLocal() throws {
        let binder = store.createBinder(title: "Old")
        binder.needsSync = false
        var remoteCopy = binder.payload
        remoteCopy.title = "Renamed elsewhere"
        remoteCopy.updatedAt = binder.updatedAt.addingTimeInterval(60)

        try engine().apply(ChangeSet(binders: [remoteCopy], pages: [], serverTime: .now), context: context)
        XCTAssertEqual(binder.title, "Renamed elsewhere")
    }

    func testOlderRemoteIsIgnored() throws {
        let binder = store.createBinder(title: "Current")
        binder.needsSync = false
        var remoteCopy = binder.payload
        remoteCopy.title = "Ancient"
        remoteCopy.updatedAt = binder.updatedAt.addingTimeInterval(-60)

        try engine().apply(ChangeSet(binders: [remoteCopy], pages: [], serverTime: .now), context: context)
        XCTAssertEqual(binder.title, "Current")
    }

    func testLocalDeleteIsPushedAsTombstone() async throws {
        let binder = store.createBinder(title: "Gone soon")
        let remote = FakeSyncRemote()
        let sync = engine()
        await sync.sync(user: user, remote: remote, context: context)

        store.delete(binder)
        await sync.sync(user: user, remote: remote, context: context)

        XCTAssertEqual(remote.deletes.map(\.1), [binder.id])
        XCTAssertNotNil(remote.binders[binder.id]?.deletedAt)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SyncTombstone>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Binder>()), 0, "tombstoned binder is not pulled back")
    }

    func testRemoteDeleteRemovesSyncedLocalCopy() throws {
        let binder = store.createBinder(title: "Deleted on iPad")
        binder.needsSync = false
        var remoteCopy = binder.payload
        remoteCopy.deletedAt = .now

        try engine().apply(ChangeSet(binders: [remoteCopy], pages: [], serverTime: .now), context: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Binder>()), 0)
    }

    func testOfflineKeepsChangesQueued() async {
        let binder = store.createBinder(title: "Offline edit")
        let remote = FakeSyncRemote()
        remote.offline = true
        let sync = engine()
        await sync.sync(user: user, remote: remote, context: context)

        XCTAssertTrue(binder.needsSync)
        guard case .failed(let message) = sync.status else { return XCTFail("expected failure") }
        XCTAssertTrue(message.contains("offline"))
    }

    func testLocalEditsMarkForSync() {
        let binder = store.createBinder(title: "B")
        let page = store.addPage(to: binder)
        binder.needsSync = false
        page.needsSync = false

        store.rename(binder, to: "B2")
        var grid = page.grid
        grid.setCard(entei(), at: 0)
        page.grid = grid

        XCTAssertTrue(binder.needsSync)
        XCTAssertTrue(page.needsSync)
    }

    func testPayloadRoundTripsThroughServerJSON() throws {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(entei(), at: 0, state: .owned)
        let binderID = UUID()
        let payload = PagePayload(
            id: UUID(), binderId: binderID, title: "P", description: "", tags: ["entei"], sortOrder: 2,
            updatedAt: Date(timeIntervalSince1970: 1_765_274_400.123), grid: grid
        )
        let data = try SupabaseDate.encoder.encode(payload)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let slots = try XCTUnwrap((json["grid"] as? [String: Any])?["slots"] as? [[String: Any]])
        XCTAssertEqual(slots.count, 4)
        XCTAssertEqual(slots[0]["state"] as? String, "owned")
        XCTAssertNil(slots[1]["card"], "empty slots send no card")

        // Server echoes it back with microseconds and explicit nulls.
        let serverJSON = """
        {"binders":[],"serverTime":"2026-12-09T10:00:00.123456+00:00","pages":[{
          "id":"\(payload.id)","binderId":"\(binderID)","title":"P","description":"","tags":["entei"],
          "sortOrder":2,"updatedAt":"2025-12-09T10:00:00.123+00:00","deletedAt":null,
          "grid":{"layout":"pocket4","slots":[
            {"card":{"id":"neo3-6","name":"Entei","setName":"Neo Revelation","number":"6","language":"en"},"state":"owned"},
            {"card":null,"state":"empty"},{"card":null,"state":"empty"},{"card":null,"state":"empty"}]}}]}
        """
        let changes = try SupabaseDate.decoder.decode(ChangeSet.self, from: Data(serverJSON.utf8))
        XCTAssertEqual(changes.pages.first?.grid, grid)
        XCTAssertNil(changes.publicPages, "an older server doesn't send it")
    }
}

extension SyncEngine.Status {
    var isSynced: Bool {
        if case .synced = self { return true }
        return false
    }
}
