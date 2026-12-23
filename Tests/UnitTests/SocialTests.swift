import SwiftData
import XCTest
@testable import Bindle

final class SocialDecodingTests: XCTestCase {
    func testSaveResultDecodesServerShape() throws {
        let json = """
        {"counted":true,"saveCount":2,"page":{"id":"cccccccc-0000-0000-0000-000000000001",
          "binderId":"aaaaaaaa-0000-0000-0000-000000000002","title":"Legendary beasts","description":"",
          "tags":["beasts"],"sortOrder":0,"updatedAt":"2026-12-09T10:00:00.123456+00:00","deletedAt":null,
          "sourcePageId":"bbbbbbbb-0000-0000-0000-000000000001","sourceCreatorUsername":"ash",
          "grid":{"layout":"pocket9","slots":[
            {"card":{"id":"c1","name":"Entei","setName":"S","number":"1","language":"en"},"state":"wanted"},
            {"card":null,"state":"empty"}]}}}
        """
        let result = try SupabaseDate.decoder.decode(SaveResult.self, from: Data(json.utf8))
        XCTAssertTrue(result.counted)
        XCTAssertEqual(result.saveCount, 2)
        XCTAssertEqual(result.page.sourceCreatorUsername, "ash")
        XCTAssertEqual(result.page.grid.progress.wanted, 1)
        XCTAssertEqual(result.page.grid.layout, .pocket9)
    }

    func testNotificationText() throws {
        let json = """
        [{"id":"dddddddd-0000-0000-0000-000000000001","type":"page_saved","eventCount":3,"milestone":null,
          "body":null,"actorUsername":"brock","pageId":null,"pageTitle":"Legendary beasts","readAt":null,
          "updatedAt":"2026-12-09T10:00:00+00:00"},
         {"id":"dddddddd-0000-0000-0000-000000000002","type":"likes_milestone","eventCount":1,"milestone":50,
          "body":null,"actorUsername":null,"pageId":null,"pageTitle":"Kanto","readAt":"2026-12-09T11:00:00+00:00",
          "updatedAt":"2026-12-09T10:00:00+00:00"}]
        """
        let items = try SupabaseDate.decoder.decode([BindleNotification].self, from: Data(json.utf8))
        XCTAssertEqual(items[0].text, "@brock and 2 others saved “Legendary beasts”.")
        XCTAssertTrue(items[0].isUnread)
        XCTAssertEqual(items[1].text, "“Kanto” reached 50 likes.")
        XCTAssertFalse(items[1].isUnread)
    }

    func testReactionsDecode() throws {
        let json = #"{"liked":["bbbbbbbb-0000-0000-0000-000000000001"],"saved":[]}"#
        let reactions = try JSONDecoder().decode(PageReactions.self, from: Data(json.utf8))
        XCTAssertEqual(reactions.liked, [UUID(uuidString: "bbbbbbbb-0000-0000-0000-000000000001")!])
        XCTAssertTrue(reactions.saved.isEmpty)
    }

    func testSavedCopyStartsEveryCardWanted() {
        let cards = FixtureCardCatalog.shared.cards
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(cards[0], at: 0, state: .owned)
        grid.setCard(cards[1], at: 2, state: .wanted)
        let copy = grid.savedCopy()
        XCTAssertEqual(copy.progress.owned, 0)
        XCTAssertEqual(copy.progress.wanted, 2)
        XCTAssertEqual(copy.cards, grid.cards, "same cards in the same pockets")
        XCTAssertTrue(copy.slots[1].isEmpty)
    }
}

/// Social double that records calls and can fail.
final class FakeSocial: SocialService, @unchecked Sendable {
    var error: Error?
    var likeCalls: [(UUID, Bool)] = []
    var savedInto: [BinderPayload] = []

    func like(_ pageID: UUID, liked: Bool) async throws -> LikeResult {
        likeCalls.append((pageID, liked))
        if let error { throw error }
        return LikeResult(liked: liked, likeCount: liked ? 11 : 10)
    }

    func save(_ pageID: UUID, copyID: UUID, into binder: BinderPayload) async throws -> SaveResult {
        if let error { throw error }
        savedInto.append(binder)
        let source = FixtureDiscoveryService().pages[0]
        return SaveResult(counted: true, saveCount: 7, page: PagePayload(
            id: copyID, binderId: binder.id, title: source.title, description: "", tags: source.tags,
            sortOrder: 5, updatedAt: Date(timeIntervalSince1970: 1_765_000_000), sourcePageId: pageID,
            sourceCreatorUsername: "ash", grid: source.grid.savedCopy()
        ))
    }

    func reactions(for pageIDs: [UUID]) async throws -> PageReactions {
        PageReactions(liked: Set(pageIDs), saved: [])
    }

    func notifications() async throws -> [BindleNotification] { [] }
    func markNotificationsRead() async throws {}
    func leaderboard() async throws -> Leaderboard { Leaderboard(month: .now, entries: []) }
}

@MainActor
final class PageSocialModelTests: XCTestCase {
    private let page = FixtureDiscoveryService().pages[0]

    func testLikeUsesServerCount() async {
        let social = FakeSocial()
        let model = PageSocialModel(page: page, social: social)
        await model.toggleLike()
        XCTAssertTrue(model.liked)
        XCTAssertEqual(model.likeCount, 11)
        XCTAssertEqual(social.likeCalls.first?.1, true)
    }

    func testFailedLikeRevertsAndExplains() async {
        let social = FakeSocial()
        social.error = SupabaseError.message("You can't like your own page.")
        let model = PageSocialModel(page: page, social: social)
        await model.toggleLike()
        XCTAssertFalse(model.liked)
        XCTAssertEqual(model.likeCount, page.likeCount)
        XCTAssertEqual(model.errorText, "You can't like your own page.")
    }

    func testOfflineLikeMessage() async {
        let social = FakeSocial()
        social.error = SupabaseError.offline
        let model = PageSocialModel(page: page, social: social)
        await model.toggleLike()
        XCTAssertEqual(model.errorText, "You're offline. Connect to like this page.")
    }

    func testLoadReadsReactions() async {
        let model = PageSocialModel(page: page, social: FakeSocial())
        await model.load()
        XCTAssertTrue(model.liked)
        XCTAssertFalse(model.saved)
    }
}

@MainActor
final class PageSaverTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let source = FixtureDiscoveryService().pages[0]

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    func testSaveCreatesCreditedCopyWithEveryCardWanted() async throws {
        XCTAssertGreaterThan(source.grid.progress.owned, 0, "fixture should have owned cards")
        let binder = BinderStore(context: context).createBinder(title: "Mine")
        BinderStore(context: context).addPage(to: binder)
        let social = FakeSocial()

        let outcome = try await PageSaver(context: context, social: social).save(source, into: binder, isOwnPage: false)

        XCTAssertEqual(social.savedInto.map(\.id), [binder.id], "binder is sent so the server has it")
        XCTAssertEqual(outcome.page.binder?.id, binder.id)
        XCTAssertEqual(outcome.page.sourcePageID, source.id)
        XCTAssertEqual(outcome.page.sourceCreatorUsername, "ash")
        XCTAssertEqual(outcome.page.grid.progress.owned, 0)
        XCTAssertEqual(outcome.page.grid.progress.wanted, source.grid.progress.filled)
        XCTAssertEqual(outcome.page.sortOrder, 1, "goes after the binder's existing pages")
        XCTAssertEqual(outcome.result?.saveCount, 7)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Page>()), 2)
    }

    func testOwnPageIsADuplicateNotASave() async throws {
        let binder = BinderStore(context: context).createBinder(title: "Mine")
        let social = FakeSocial()

        let outcome = try await PageSaver(context: context, social: social).save(source, into: binder, isOwnPage: true)

        XCTAssertTrue(social.savedInto.isEmpty, "no public save for your own page")
        XCTAssertNil(outcome.result)
        XCTAssertNil(outcome.page.sourceCreatorUsername)
        XCTAssertEqual(outcome.page.grid, source.grid.savedCopy(), "what you own decides the marks, not the page")
    }

    func testFailedSaveLeavesNoCopy() async throws {
        let binder = BinderStore(context: context).createBinder(title: "Mine")
        let social = FakeSocial()
        social.error = SupabaseError.offline

        do {
            _ = try await PageSaver(context: context, social: social).save(source, into: binder, isOwnPage: false)
            XCTFail("expected an error")
        } catch {}
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Page>()), 0)
    }

    func testCardsYouOwnAreOwnedInTheCopy() async throws {
        let store = BinderStore(context: context)
        let cards = source.grid.cards
        let mine = store.createDraftPage()
        var grid = mine.grid
        grid.setCard(cards[0], at: 0, state: .owned)
        grid.setCard(cards[1].printing("test-foil"), at: 1, state: .owned)
        grid.setCard(cards[2], at: 2, state: .wanted)
        mine.grid = grid
        let saver = PageSaver(context: context, social: FakeSocial())
        let binder = store.createBinder(title: "Mine")
        let expected = cards.filter { [cards[0].id, cards[1].id].contains($0.id) }.count

        let saved = try await saver.save(source, into: binder, isOwnPage: false).page
        XCTAssertEqual(saved.grid.progress.owned, expected)
        XCTAssertEqual(saved.grid.cards, cards)
        XCTAssertTrue(saved.needsSync, "the server's copy is all wanted, so the marks go up")

        let blank = store.addPage(to: binder)
        try await saver.fill(blank, with: source, isOwnPage: false)
        XCTAssertEqual(blank.grid.progress.owned, expected)
    }

    func testNoteSaysWhatWillHappen() {
        let cards = Array(FixtureCardCatalog.shared.cards.prefix(3))
        var grid = PageGrid(layout: .pocket4)
        for (index, card) in cards.enumerated() { grid.setCard(card, at: index) }
        let keys = cards.map(\.printingKey)
        XCTAssertEqual(AlreadyOwned.note(for: [grid], owning: OwnedSet()),
                       "You don't own any of these cards yet, so they all start as wanted.")
        XCTAssertEqual(AlreadyOwned.note(for: [grid], owning: OwnedSet([keys[0]])),
                       "You own 1 of these 3 cards, so it'll be marked owned. The rest start as wanted.")
        XCTAssertEqual(AlreadyOwned.note(for: [grid], owning: OwnedSet(keys.prefix(2))),
                       "You own 2 of these 3 cards, so they'll be marked owned. The rest start as wanted.")
        XCTAssertEqual(AlreadyOwned.note(for: [grid], owning: OwnedSet(keys)),
                       "You own all 3 cards, so they'll all be marked owned.")
    }

    // MARK: "Copy a page" fills the blank page

    func testFillingABlankPageKeepsItsPlaceAndCreditsTheCreator() async throws {
        let store = BinderStore(context: context)
        let binder = store.createBinder(title: "Mine")
        let blank = store.addPage(to: binder)
        store.addPage(to: binder)
        let oldID = blank.id

        try await PageSaver(context: context, social: FakeSocial()).fill(blank, with: source, isOwnPage: false)

        XCTAssertEqual(binder.pages.count, 2, "no extra page")
        XCTAssertEqual(binder.orderedPages.first?.id, blank.id, "stays first")
        XCTAssertNotEqual(blank.id, oldID, "takes the server copy's id")
        XCTAssertEqual(try context.fetch(FetchDescriptor<SyncTombstone>()).map(\.targetID), [oldID])
        XCTAssertEqual(blank.title, source.title, "an unnamed page takes the design's name")
        XCTAssertEqual(blank.sourceCreatorUsername, "ash")
        XCTAssertEqual(blank.grid.progress.owned, 0)
        XCTAssertEqual(blank.grid.progress.wanted, source.grid.progress.filled)
        XCTAssertTrue(blank.needsSync)
    }

    func testFillingALoosePageMovesItIntoTheChosenBinder() async throws {
        let store = BinderStore(context: context)
        let page = store.createDraftPage(title: "Beasts", layout: .pocket4)
        let binder = store.createBinder(title: "Mine")
        let social = FakeSocial()

        do {
            try await PageSaver(context: context, social: social).fill(page, with: source, isOwnPage: false)
            XCTFail("needs a binder")
        } catch {}
        XCTAssertTrue(page.grid.cards.isEmpty)
        XCTAssertTrue(social.savedInto.isEmpty)

        try await PageSaver(context: context, social: social).fill(page, with: source, isOwnPage: false, movingInto: binder)
        XCTAssertEqual(page.binder?.id, binder.id)
        XCTAssertEqual(page.title, "Beasts", "a name you gave stays")
        XCTAssertEqual(page.grid.layout, source.grid.layout, "an empty binder takes the design's size")
    }

    func testFailedFillLeavesTheBlankPageAlone() async throws {
        let store = BinderStore(context: context)
        let blank = store.addPage(to: store.createBinder(title: "Mine"))
        let oldID = blank.id
        let social = FakeSocial()
        social.error = SupabaseError.offline
        do {
            try await PageSaver(context: context, social: social).fill(blank, with: source, isOwnPage: false)
            XCTFail("expected an error")
        } catch {}
        XCTAssertEqual(blank.id, oldID)
        XCTAssertTrue(blank.grid.cards.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SyncTombstone>()), 0)
    }

    func testFillingFromMyPagesKeepsStatesAndTheBinderSize() throws {
        let store = BinderStore(context: context)
        let cards = FixtureCardCatalog.shared.cards
        let original = store.createDraftPage(title: "Mine", layout: .pocket9)
        var grid = PageGrid(layout: .pocket9)
        for index in 0..<5 { grid.setCard(cards[index], at: index, state: index == 0 ? .owned : .wanted) }
        original.grid = grid
        let binder = store.createBinder(title: "Small", layout: .pocket4)
        let blank = store.addPage(to: binder)

        PageSaver(context: context, social: FakeSocial()).fill(blank, withCopyOf: original)

        XCTAssertEqual(blank.grid.layout, .pocket4)
        XCTAssertEqual(blank.grid.progress.owned, 1)
        XCTAssertEqual(blank.grid.cards.count, 4)
        XCTAssertEqual(binder.bank.cards.map(\.id), [cards[4].id], "the card that doesn't fit goes to the bank")
        XCTAssertEqual(original.grid, grid, "the original is untouched")
    }

    func testSyncPullKeepsAttribution() throws {
        let binder = BinderStore(context: context).createBinder(title: "Mine")
        var payload = PagePayload(
            id: UUID(), binderId: binder.id, title: "Copy", description: "", tags: [], sortOrder: 0,
            updatedAt: .now, grid: PageGrid()
        )
        payload.sourcePageId = source.id
        payload.sourceCreatorUsername = "ash"
        try SyncEngine(defaults: UserDefaults(suiteName: UUID().uuidString)!)
            .apply(ChangeSet(binders: [], pages: [payload], serverTime: .now), context: context)
        let page = try XCTUnwrap(context.fetch(FetchDescriptor<Page>()).first)
        XCTAssertEqual(page.sourceCreatorUsername, "ash")
        XCTAssertEqual(page.sourcePageID, source.id)
    }
}

final class SupabaseSocialTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    func testSavePushesBinderThenCopies() async throws {
        let paths = PathLog()
        StubURLProtocol.handler = { request in
            paths.append(request.url!.path)
            let body: String
            if request.url!.path.hasSuffix("sync_binder") {
                body = #""saved""#
            } else {
                body = """
                {"counted":true,"saveCount":1,"page":{"id":"cccccccc-0000-0000-0000-000000000001",
                 "binderId":"aaaaaaaa-0000-0000-0000-000000000002","title":"T","description":"","tags":[],
                 "sortOrder":0,"updatedAt":"2026-12-09T10:00:00+00:00","grid":{"layout":"pocket4","slots":[]}}}
                """
            }
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let social = SupabaseSocialService(http: http) { "user-jwt" }
        let binder = BinderPayload(
            id: UUID(), title: "B", description: "", defaultLayout: "pocket9", languageFocus: "en",
            sortOrder: 0, updatedAt: .now
        )

        let result = try await social.save(UUID(), copyID: UUID(), into: binder)

        XCTAssertEqual(paths.all, ["/rest/v1/rpc/sync_binder", "/rest/v1/rpc/save_page"])
        XCTAssertEqual(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer user-jwt")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["binder"] as? String, binder.id.uuidString)
        XCTAssertEqual(result.page.grid.layout, .pocket4)
    }
}

final class PathLog: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []

    func append(_ path: String) {
        lock.lock()
        paths.append(path)
        lock.unlock()
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return paths
    }
}

final class FeedCountFormatTests: XCTestCase {
    func testCompactCounts() {
        XCTAssertEqual(PageSocialActions.compact(340), "340")
        XCTAssertEqual(PageSocialActions.compact(2_150), "2.1k")
        XCTAssertEqual(PageSocialActions.compact(12_900), "12k")
    }
}
