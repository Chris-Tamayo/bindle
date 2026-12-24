import SwiftData
import XCTest
@testable import Bindle

/// Card banks back up to the account, and an owned card survives two devices.
@MainActor
final class CardBankSyncTests: XCTestCase {
    /// One phone: its own data and settings.
    @MainActor
    private struct Phone {
        let container: ModelContainer
        let sync: SyncEngine
        var context: ModelContext { container.mainContext }
        var store: BinderStore { BinderStore(context: context) }

        init() throws {
            container = try ModelContainer(
                for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
                configurations: ModelConfiguration("\(UUID())", isStoredInMemoryOnly: true)
            )
            sync = SyncEngine(defaults: UserDefaults(suiteName: "CardBankSyncTests.\(UUID())")!)
        }

        func binders() throws -> [Binder] { try context.fetch(FetchDescriptor<Binder>()) }
        func pages() throws -> [Page] { try context.fetch(FetchDescriptor<Page>()) }
    }

    private let user = UUID()
    private var remote: FakeSyncRemote!
    private var mine: Phone!

    override func setUp() async throws {
        remote = FakeSyncRemote()
        mine = try Phone()
    }

    private func run(_ phone: Phone) async {
        await phone.sync.sync(user: user, remote: remote, context: phone.context)
    }

    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    private func change(_ binder: Binder, _ edit: (inout CardBank) -> Void) {
        var bank = binder.bank
        edit(&bank)
        binder.bank = bank
    }

    func testABankOnThePhoneUploadsTheFirstTimeAndReachesAnother() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        change(binder) { $0.keepOwned(card("a")); $0.add(card("b")) }
        XCTAssertNil(binder.bank.pending, "as stored before banks synced")
        await run(mine)
        XCTAssertEqual(remote.bankUploads.first?.cards.map(\.key), ["a", "b"])
        XCTAssertEqual(binder.bank.pending, [:])

        let other = try Phone()
        await run(other)
        let copy = try XCTUnwrap(other.binders().first)
        XCTAssertEqual(copy.bank.cards.map(\.id), ["a", "b"])
        XCTAssertEqual(copy.bank.ownedCards.map(\.id), ["a"])

        await run(mine)
        XCTAssertEqual(remote.bankUploads.count, 1, "nothing changed, nothing sent")
    }

    func testOnlyChangesUploadAndRemovalsReachTheOtherPhone() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        change(binder) { $0.keepOwned(card("a")); $0.add(card("b")) }
        await run(mine)
        let other = try Phone()
        await run(other)

        change(binder) { $0.removeAll() }
        XCTAssertNotNil(binder.bankData, "an emptied bank still has removals to send")
        await run(mine)
        let sent = try XCTUnwrap(remote.bankUploads.last?.cards)
        XCTAssertTrue(sent.allSatisfy(\.removed))
        XCTAssertEqual(sent.map(\.knewOwned), [true, false])
        await run(other)
        XCTAssertTrue(try XCTUnwrap(other.binders().first).bank.isEmpty)
    }

    func testAnEditDuringTheUploadStillGoesUp() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        change(binder) { $0.add(card("a")) }
        remote.onBankPush = { [self] in change(binder) { $0.keepOwned(self.card("a")) } }
        await run(mine)
        XCTAssertTrue(binder.bank.isOwned(card("a")), "the download doesn't undo it")
        remote.onBankPush = nil
        await run(mine)
        XCTAssertEqual(remote.bankUploads.last?.cards.first?.owned, true)
    }

    func testChangesHereWaitForTheirAnswer() {
        var bank = CardBank()
        bank.beginSync()
        bank.keepOwned(card("a"))
        bank.apply([
            BankCard(bankId: UUID(), key: "a", card: nil, position: 0, owned: false, removed: true),
            BankCard(bankId: UUID(), key: "b", card: card("b"), position: 1, owned: true, removed: false),
        ])
        XCTAssertEqual(bank.ownedCards.map(\.id), ["a", "b"])
        XCTAssertEqual(Array((bank.pending ?? [:]).keys), ["a"], "what came down isn't sent back")
    }

    func testAPageJoiningABinderMovesItsBankOnBothPhones() async throws {
        let page = mine.store.createDraftPage()
        var bank = page.bank
        bank.keepOwned(card("a"))
        page.bank = bank
        let binder = mine.store.createBinder(title: "Pulls")
        await run(mine)
        let other = try Phone()
        await run(other)

        mine.store.move(page, to: binder)
        await run(mine)
        await run(other)
        let theirs = try XCTUnwrap(other.binders().first)
        XCTAssertEqual(theirs.bank.ownedCards.map(\.id), ["a"])
        XCTAssertTrue(try XCTUnwrap(theirs.pages.first).ownBank.isEmpty)
        XCTAssertEqual(remote.bankCards[page.id]?["a"]?.removed, true)
        XCTAssertEqual(remote.bankCards[binder.id]?["a"]?.owned, true)
    }

    func testAnOwnedCardReturnsWhenAnotherPhonesPageReplacesItsPocket() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        let page = mine.store.addPage(to: binder)
        change(binder) { $0.keepOwned(card("a")) }
        await run(mine)
        var theirs = page.payload

        page.placeFromBank("a", into: 0, state: .owned)
        await run(mine)
        XCTAssertTrue(binder.bank.isEmpty)
        theirs.title = "Edited on the iPad"
        theirs.updatedAt = page.updatedAt.addingTimeInterval(60)
        remote.pages[page.id] = theirs
        await run(mine)

        XCTAssertEqual(page.title, "Edited on the iPad")
        XCTAssertTrue(page.grid.cards.isEmpty)
        XCTAssertEqual(binder.bank.ownedCards.map(\.id), ["a"], "not lost with the pocket")
        await run(mine)
        XCTAssertEqual(remote.bankCards[binder.id]?["a"]?.owned, true)
    }

    func testABinderDeletedElsewhereStaysForAnOwnedCardOnlyThisPhoneHas() async throws {
        let kept = mine.store.createBinder(title: "Kept")
        let gone = mine.store.createBinder(title: "Gone")
        for binder in [kept, gone] { change(binder) { $0.keepOwned(card(binder.title)) } }
        await run(mine)
        change(kept) { $0.keepOwned(card("new")) }
        let oldID = kept.id
        for id in [kept.id, gone.id] { remote.binders[id]?.deletedAt = .now }
        await run(mine)

        let left = try mine.binders()
        XCTAssertEqual(left.map(\.title), ["Kept"])
        XCTAssertNotEqual(left.first?.id, oldID)
        await run(mine)
        XCTAssertEqual(remote.bankCards[kept.id]?.count, 2, "backed up under the new binder")
    }

    func testUndoingClearPageKeepsWhatElseIsInTheBank() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        let page = mine.store.addPage(to: binder)
        var grid = page.grid
        grid.setCard(card("a"), at: 0, state: .owned)
        page.grid = grid
        change(binder) { $0.add(card("a")) }
        await run(mine)
        let history = PageHistory(page)
        mine.store.clear(page)
        history.record(page)
        change(binder) { $0.add(card("b")) }
        history.undo(on: page, store: mine.store)
        XCTAssertEqual(binder.bank.cards.map(\.id), ["a", "b"])
        XCTAssertTrue(binder.bank.ownedCards.isEmpty)
        XCTAssertEqual(page.grid, grid)
    }

    func testUndoSkipsBankCardsFromAnotherDevice() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        let page = mine.store.addPage(to: binder)
        await run(mine)
        let other = try Phone()
        await run(other)
        let theirs = try XCTUnwrap(try other.binders().first)
        change(theirs) { $0.add(card("theirs")) }
        await run(other)

        let history = PageHistory(page)
        await run(mine)
        history.record(page)
        XCTAssertEqual(binder.bank.cards.map(\.id), ["theirs"])
        XCTAssertFalse(history.canUndo, "it wasn't changed here")
        change(binder) { $0.add(card("mine")) }
        history.record(page)
        history.undoAll(on: page, store: mine.store)
        XCTAssertEqual(binder.bank.cards.map(\.id), ["theirs"])
    }

    func testAServerWithoutBanksAndAFailedBankDontStopSync() async throws {
        let binder = mine.store.createBinder(title: "Pulls")
        change(binder) { $0.keepOwned(card("a")) }
        remote.keepsBanks = false
        await run(mine)
        guard case .synced = mine.sync.status else { return XCTFail("expected synced") }
        XCTAssertEqual(binder.bank.pending?.count, 1, "waits for a server that keeps it")

        remote.keepsBanks = true
        remote.bankError = .server(status: 500)
        let page = Page(title: "From the iPad").payload
        remote.pages[page.id] = page
        await run(mine)
        guard case .failed = mine.sync.status else { return XCTFail("expected failed") }
        XCTAssertEqual(try mine.pages().map(\.title), ["From the iPad"], "pages still come down")

        remote.bankError = nil
        await run(mine)
        XCTAssertEqual(remote.bankCards[binder.id]?["a"]?.owned, true)
    }
}
