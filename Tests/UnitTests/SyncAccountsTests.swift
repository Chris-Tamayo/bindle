import SwiftData
import XCTest
@testable import Bindle

/// Sync on by default, the off switch, and whose binders are on the device.
@MainActor
final class SyncAccountsTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var store: BinderStore { BinderStore(context: context) }
    private var defaults: UserDefaults!
    private var sync: SyncEngine!
    private var remote: FakeSyncRemote!
    private let user = UUID()
    private let other = UUID()

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        defaults = UserDefaults(suiteName: "SyncAccountsTests.\(UUID())")
        sync = SyncEngine(defaults: defaults)
        remote = FakeSyncRemote()
        remote.serverTime = .now
    }

    private func run(as id: UUID? = nil, on server: FakeSyncRemote? = nil) async {
        await sync.sync(user: id ?? user, remote: server ?? remote, context: context)
    }

    private func binders() throws -> [Binder] {
        try context.fetch(FetchDescriptor<Binder>(sortBy: [SortDescriptor(\.title)]))
    }

    private func grid(_ id: String) -> PageGrid {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(CardRef(id: id, name: id, setName: "Neo", number: "6", language: .en), at: 0)
        return grid
    }

    // MARK: On by default

    func testFirstSignInUploadsWithoutAsking() async throws {
        let binder = store.createBinder(title: "Mine")
        store.addPage(to: binder)
        XCTAssertTrue(sync.isOn(for: user))
        await run()
        XCTAssertEqual(remote.binders.count, 1)
        XCTAssertEqual(remote.pages.count, 1)
        XCTAssertEqual(sync.deviceOwner, user)
    }

    func testFirstSignInKeepsBothSidesBinders() async throws {
        let local = store.createBinder(title: "Here")
        let cloud = Binder(title: "There").payload
        remote.binders[cloud.id] = cloud
        await run()
        XCTAssertEqual(try binders().map(\.title), ["Here", "There"])
        XCTAssertEqual(remote.binders[cloud.id], cloud, "the account's own binder isn't touched")
        XCTAssertNotNil(remote.binders[local.id])
    }

    func testOldBindersGetTodaysDateSoOtherDevicesSeeThem() async throws {
        let first = store.createBinder(title: "First")
        let second = store.createBinder(title: "Second")
        first.touch(Date(timeIntervalSince1970: 1_000))
        second.touch(Date(timeIntervalSince1970: 2_000))
        let start = Date.now.addingTimeInterval(-1)
        await run()
        XCTAssertGreaterThan(first.updatedAt, start)
        XCTAssertLessThan(first.updatedAt, second.updatedAt, "recently edited keeps its order")
    }

    func testEditDuringUploadStillGoesUpNextTime() async throws {
        let binder = store.createBinder(title: "Before")
        remote.onPush = { binder.title = "After"; binder.touch(.now.addingTimeInterval(5)) }
        await run()
        XCTAssertTrue(binder.needsSync)
        remote.onPush = nil
        await run()
        XCTAssertEqual(remote.binders[binder.id]?.title, "After")
    }

    func testBinderDeletedDuringUploadIsSafe() async throws {
        let first = store.createBinder(title: "First")
        let second = store.createBinder(title: "Second")
        remote.onPush = { [store, remote] in
            remote?.onPush = nil
            store.delete(remote?.binders[first.id] == nil ? first : second)
        }
        await run()
        XCTAssertEqual(try binders().count, 1)
        guard case .synced = sync.status else { return XCTFail("expected synced") }
    }

    func testCallsTakeTurns() async throws {
        store.createBinder(title: "One")
        async let first: Void = run()
        async let second: Void = run()
        _ = await (first, second)
        XCTAssertEqual(remote.pulls, 3, "catch-up and pull, then the second call's own pull")
        guard case .synced = sync.status else { return XCTFail("expected synced") }
    }

    // MARK: Another account

    func testAnotherAccountIsAskedFirst() async throws {
        store.createBinder(title: "Theirs")
        await run(as: other, on: FakeSyncRemote())
        let cloud = Binder(title: "Mine").payload
        remote.binders[cloud.id] = cloud
        await run()
        XCTAssertTrue(sync.belongsToAnotherAccount(than: user))
        XCTAssertEqual(remote.binders.count, 1, "nothing uploaded")
        XCTAssertEqual(try binders().map(\.title), ["Theirs"], "nothing mixed in")
        XCTAssertThrowsError(try sync.checkBindersBelong(to: user, context: context))
    }

    func testAddingBindersMakesPrivateCopies() async throws {
        let binder = store.createBinder(title: "Shared iPad")
        let page = store.addPage(to: binder)
        page.isPublic = true
        let theirs = FakeSyncRemote()
        await run(as: other, on: theirs)
        let oldBinder = binder.id
        let oldPage = page.id

        try sync.addDeviceBinders(to: user, context: context)
        await run()

        XCTAssertNotEqual(binder.id, oldBinder)
        XCTAssertFalse(page.isPublic)
        XCTAssertEqual(remote.pages[page.id]?.binderId, binder.id)
        XCTAssertNil(remote.binders[oldBinder])
        XCTAssertNotNil(theirs.binders[oldBinder])
        XCTAssertNil(theirs.binders[oldBinder]?.deletedAt)
        XCTAssertNotNil(theirs.pages[oldPage])
        XCTAssertEqual(try binders().count, 1)
    }

    func testDeviceWithNoBindersSwitchesAccounts() async throws {
        await run(as: other, on: FakeSyncRemote())
        let cloud = Binder(title: "Mine").payload
        remote.binders[cloud.id] = cloud
        await run()
        XCTAssertEqual(sync.deviceOwner, user)
        XCTAssertEqual(try binders().map(\.title), ["Mine"])
    }

    func testOlderInstallsKeepTheirOwner() async throws {
        store.createBinder(title: "Theirs")
        defaults.set(true, forKey: "sync.consent.\(other)")
        defaults.set(Date.now, forKey: "sync.lastPull.\(other)")
        XCTAssertTrue(sync.belongsToAnotherAccount(than: user))
        XCTAssertFalse(sync.belongsToAnotherAccount(than: other))
    }

    func testDeletingTheAccountFreesTheBinders() async throws {
        let binder = store.createBinder(title: "Kept")
        store.addPage(to: binder)
        await run(as: other, on: FakeSyncRemote())
        try sync.accountDeleted(other, context: context)
        XCTAssertNil(sync.deviceOwner)
        await run()
        XCTAssertEqual(remote.binders.count, 1)
        XCTAssertEqual(remote.pages.count, 1)
    }

    // MARK: Off, then on again

    func testPageEditedOnBothSidesIsKeptTwice() async throws {
        let binder = store.createBinder(title: "B")
        let page = store.addPage(to: binder, title: "Page")
        await run()
        let id = page.id
        sync.setOn(false, for: user)
        page.grid = grid("here")
        remote.pages[id]?.grid = grid("elsewhere")
        remote.pages[id]?.updatedAt = .now.addingTimeInterval(60)

        sync.setOn(true, for: user)
        await run()

        let pages = binder.pages.sorted { $0.title < $1.title }
        XCTAssertEqual(pages.map(\.title), ["Page", "Page (this iPhone)"])
        XCTAssertEqual(pages.first?.id, id)
        XCTAssertEqual(pages.first?.grid, grid("elsewhere"))
        XCTAssertEqual(pages.last?.grid, grid("here"))
        XCTAssertEqual(remote.pages.count, 2)
    }

    func testEditWhileOffUploadsWithoutACopy() async throws {
        let binder = store.createBinder(title: "B")
        let page = store.addPage(to: binder, title: "Page")
        await run()
        remote.serverTime = .now
        await run()
        sync.setOn(false, for: user)
        page.grid = grid("here")
        sync.setOn(true, for: user)
        await run()
        XCTAssertEqual(binder.pages.count, 1)
        XCTAssertEqual(remote.pages[page.id]?.grid, grid("here"))
    }

    func testBinderDeletedElsewhereButEditedHereStays() async throws {
        let binder = store.createBinder(title: "B")
        let page = store.addPage(to: binder)
        await run()
        let id = binder.id
        sync.setOn(false, for: user)
        page.grid = grid("here")
        try await remote.delete(kind: .binder, id: id, at: .now)
        try await remote.delete(kind: .page, id: page.id, at: .now)
        sync.setOn(true, for: user)
        await run()
        XCTAssertEqual(try binders().map(\.title), ["B"])
        XCTAssertNotEqual(binder.id, id)
        XCTAssertEqual(remote.pages[page.id]?.grid, grid("here"))
    }

    func testSharingTurnsSyncBackOn() async throws {
        let binder = store.createBinder(title: "B")
        sync.setOn(false, for: user)
        try await sync.syncToShare(user: user, remote: remote, context: context)
        XCTAssertTrue(sync.isOn(for: user))
        XCTAssertNotNil(remote.binders[binder.id])
    }
}
