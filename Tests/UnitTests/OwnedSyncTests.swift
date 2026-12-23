import SwiftData
import XCTest
@testable import Bindle

/// The owned list follows the account from phone to phone.
@MainActor
final class OwnedSyncTests: XCTestCase {
    @MainActor
    private struct Phone {
        let container: ModelContainer
        let sync = SyncEngine(defaults: UserDefaults(suiteName: "OwnedSyncTests.\(UUID())")!)
        var context: ModelContext { container.mainContext }
        var store: BinderStore { BinderStore(context: context) }
        var library: OwnedLibrary { OwnedLibrary(context: context) }

        init() throws {
            container = try ModelContainer(
                for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
                configurations: ModelConfiguration("\(UUID())", isStoredInMemoryOnly: true)
            )
        }

        func pages() throws -> [Page] { try context.fetch(FetchDescriptor<Page>(sortBy: [SortDescriptor(\.title)])) }
        func states() throws -> [[SlotState]] { try pages().map { $0.grid.slots.filter { !$0.isEmpty }.map(\.state) } }
    }

    private let user = UUID()
    private var remote: FakeSyncRemote!
    private var mine: Phone!
    private var theirs: Phone!

    override func setUp() async throws {
        remote = FakeSyncRemote()
        remote.serverTime = .now
        mine = try Phone()
        theirs = try Phone()
    }

    private func run(_ phones: Phone...) async {
        for phone in phones { await phone.sync.sync(user: user, remote: remote, context: phone.context) }
    }

    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    private func add(_ card: CardRef, _ state: SlotState, to phone: Phone, title: String) {
        let page = phone.store.createDraftPage(title: title)
        var grid = page.grid
        grid.setCard(card, at: 0, state: state)
        page.grid = grid
        phone.store.persist()
    }

    func testOwningAndNotOwningReachTheOtherPhonesPages() async throws {
        add(card("a"), .wanted, to: mine, title: "Mine")
        add(card("a"), .wanted, to: theirs, title: "Theirs")
        await run(mine, theirs, mine)
        _ = OwnedMoves(context: mine.context).cardsBecameOwned([card("a")])
        mine.library.setCondition(.nearMint, for: card("a"))
        await run(mine, theirs)
        XCTAssertEqual(try theirs.states(), [[.owned], [.owned]])
        XCTAssertEqual(theirs.library.entry(for: card("a"))?.condition, .nearMint)

        _ = OwnedMoves(context: theirs.context).disown(card("a"))
        await run(theirs, mine)
        XCTAssertEqual(try mine.states(), [[.wanted], [.wanted]])
        XCTAssertTrue(mine.sync.status.isSynced)
        let uploads = remote.ownedUploads.count
        await run(mine, theirs)
        XCTAssertEqual(remote.ownedUploads.count, uploads, "nothing left to say")
    }

    func testTheLaterChangeWins() async throws {
        mine.library.own([card("a")], now: Date(timeIntervalSinceNow: -300))
        await run(mine, theirs)
        theirs.library.disown(card("a"), now: Date(timeIntervalSinceNow: -200))
        mine.library.disown(card("a"), now: Date(timeIntervalSinceNow: -150))
        mine.library.own([card("a")], now: Date(timeIntervalSinceNow: -100))
        await run(mine, theirs, mine)
        XCTAssertTrue(mine.library.owned.covers(card("a")))
        XCTAssertTrue(theirs.library.owned.covers(card("a")))
    }

    func testPagesFromBeforeTheListDontBringBackACardMarkedWanted() async throws {
        mine.library.own([card("a")])
        mine.library.disown(card("a"))
        await run(mine)
        let old = Page(title: "Old")
        var grid = old.grid
        grid.setCard(card("a"), at: 0, state: .owned)
        old.grid = grid
        theirs.context.insert(old)
        try theirs.context.save()
        await run(theirs, mine)
        XCTAssertEqual(try theirs.states(), [[.wanted]])
        XCTAssertEqual(try mine.states(), [[.wanted]])
    }

    func testAPageFromAnotherPhoneWithAnUnlistedOwnedCardJoinsTheList() async throws {
        let page = Page(title: "Old")
        var grid = page.grid
        grid.setCard(card("a"), at: 0, state: .owned)
        page.grid = grid
        remote.pages[page.id] = page.payload
        await run(mine)
        XCTAssertTrue(mine.library.owned.covers(card("a")))
        XCTAssertEqual(try mine.states(), [[.owned]])
    }

    func testAServerWithoutTheListAndAFailureDontStopPages() async throws {
        add(card("a"), .owned, to: mine, title: "Mine")
        remote.keepsOwned = false
        await run(mine)
        XCTAssertTrue(mine.sync.status.isSynced)
        XCTAssertEqual(remote.pages.count, 1)
        remote.keepsOwned = true
        remote.ownedError = .invalidResponse
        add(card("b"), .owned, to: mine, title: "Second")
        await run(mine)
        XCTAssertEqual(remote.pages.count, 2)
        XCTAssertFalse(mine.sync.status.isSynced, "and says it didn't finish")
        remote.ownedError = nil
        await run(mine)
        XCTAssertEqual(Set(remote.ownedCards.keys), ["a", "b"])
    }

    func testOwnedCardsOfAnotherAccountWaitUntilAdded() async throws {
        add(card("a"), .owned, to: mine, title: "Mine")
        await run(mine)
        mine.store.delete(try XCTUnwrap(mine.pages().first))
        await run(mine)

        let other = UUID(), account = FakeSyncRemote()
        await mine.sync.sync(user: other, remote: account, context: mine.context)
        XCTAssertTrue(account.ownedCards.isEmpty)
        try mine.sync.addDeviceBinders(to: other, context: mine.context)
        await mine.sync.sync(user: other, remote: account, context: mine.context)
        XCTAssertEqual(account.ownedCards["a"]?.owned, true)
        XCTAssertEqual(remote.ownedCards["a"]?.owned, true, "the first account keeps its own")
    }

    func testASignOutWithNothingOwnedLeavesNothingBehind() async throws {
        mine.library.own([card("a")])
        mine.library.disown(card("a"))
        await run(mine)
        let other = UUID(), account = FakeSyncRemote()
        account.ownedCards["a"] = OwnedUpload.Item(OwnedCard(card: card("a"), now: .distantPast))
        await mine.sync.sync(user: other, remote: account, context: mine.context)
        XCTAssertEqual(mine.sync.deviceOwner, other)
        XCTAssertTrue(mine.library.owned.covers(card("a")))
    }
}
