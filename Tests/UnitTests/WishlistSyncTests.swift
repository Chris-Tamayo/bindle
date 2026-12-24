import SwiftData
import XCTest
@testable import Bindle

/// Wishlist cards that aren't on a page follow the account from phone to phone.
@MainActor
final class WishlistSyncTests: XCTestCase {
    @MainActor
    private struct Phone {
        let container: ModelContainer
        let sync = SyncEngine(defaults: UserDefaults(suiteName: "WishlistSyncTests.\(UUID())")!)
        var context: ModelContext { container.mainContext }

        init() throws {
            container = try ModelContainer(
                for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
                configurations: ModelConfiguration("\(UUID())", isStoredInMemoryOnly: true)
            )
        }

        func add(_ card: CardRef) { WishlistActions(context: context).add(card) }

        func remove(_ card: CardRef) throws {
            let ids = try context.fetch(FetchDescriptor<WishlistItem>()).filter { $0.card?.id == card.id }.map(\.id)
            _ = OwnedMoves(context: context).removeItems(ids)
        }

        func wished() throws -> [String] {
            try context.fetch(FetchDescriptor<WishlistItem>()).compactMap(\.card?.id).sorted()
        }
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

    func testAddingAndRemovingReachTheOtherPhone() async throws {
        mine.add(card("a"))
        theirs.add(card("b"))
        await run(mine, theirs, mine)
        XCTAssertEqual(try mine.wished(), ["a", "b"])
        XCTAssertEqual(try theirs.wished(), ["a", "b"])

        try theirs.remove(card("a"))
        await run(theirs, mine)
        XCTAssertEqual(try mine.wished(), ["b"])
        let uploads = remote.wishlistUploads.count
        await run(mine, theirs)
        XCTAssertEqual(remote.wishlistUploads.count, uploads, "nothing left to say")
    }

    func testAChangeHereSurvivesTheAccountsAnswer() async throws {
        mine.add(card("a"))
        await run(mine, theirs)
        try mine.remove(card("a"))
        await run(mine)
        XCTAssertEqual(try mine.wished(), [], "the account's copy doesn't bring it back")
        mine.add(card("a"))
        await run(mine, theirs)
        XCTAssertEqual(try theirs.wished(), ["a"])
    }

    func testOwningACardTakesItOffEveryPhone() async throws {
        mine.add(card("a"))
        await run(mine, theirs)
        OwnedMoves(context: theirs.context).cardsBecameOwned([card("a")])
        await run(theirs, mine)
        XCTAssertEqual(try mine.wished(), [])

        let owner = try Phone()
        OwnedLibrary(context: owner.context).own([card("c")])
        mine.add(card("c"))
        // Sent before the other phone says it owns the card.
        await run(mine, owner, mine)
        XCTAssertEqual(try owner.wished(), [])
        XCTAssertEqual(try mine.wished(), [])
    }

    func testAServerWithoutTheListAndAFailureLoseNothing() async throws {
        mine.add(card("a"))
        remote.keepsWishlist = false
        await run(mine)
        XCTAssertTrue(mine.sync.status.isSynced)
        XCTAssertEqual(try mine.wished(), ["a"])
        remote.keepsWishlist = true
        remote.wishlistError = .invalidResponse
        await run(mine)
        XCTAssertFalse(mine.sync.status.isSynced, "says it didn't finish")
        remote.wishlistError = nil
        await run(mine, theirs)
        XCTAssertEqual(try theirs.wished(), ["a"])
    }

    func testAnotherAccountDoesntGetThisOnesWishlistUntilAdded() async throws {
        mine.add(card("a"))
        await run(mine)
        let other = UUID(), account = FakeSyncRemote()
        await mine.sync.sync(user: other, remote: account, context: mine.context)
        XCTAssertTrue(account.wishlistCards.isEmpty)
        try mine.sync.addDeviceBinders(to: other, context: mine.context)
        await mine.sync.sync(user: other, remote: account, context: mine.context)
        XCTAssertEqual(account.wishlistCards["a"]?.wanted, true)
        XCTAssertEqual(remote.wishlistCards["a"]?.wanted, true, "the first account keeps its own")
    }
}
