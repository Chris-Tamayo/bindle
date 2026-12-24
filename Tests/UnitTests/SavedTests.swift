import XCTest
@testable import Bindle

/// Save as an undoable bookmark and Collection › Saved (owner, 2026-12-15).
final class SavedDecodingTests: XCTestCase {
    func testReactionsReadBookmarksAndOlderServers() throws {
        let id = UUID()
        let new = try SupabaseDate.decoder.decode(PageReactions.self, from: Data("""
        {"liked":[],"saved":[],"bookmarked":["\(id.uuidString)"]}
        """.utf8))
        XCTAssertEqual(new.bookmarked, [id])
        let old = try SupabaseDate.decoder.decode(PageReactions.self, from: Data(#"{"liked":[],"saved":[]}"#.utf8))
        XCTAssertTrue(old.bookmarked.isEmpty, "servers before the migration leave bookmarked out")
    }

    func testDecodesPublicBinderWithPages() throws {
        let json = """
        {"id":"5aaaaaaa-0000-0000-0000-000000000001","title":"Kanto","description":"","creatorId":"51111111-1111-1111-1111-111111111111",
         "creatorUsername":"ash","pageCount":1,"updatedAt":"2026-12-15T08:00:00.123456+00:00",
         "cover":{"layout":"pocket9","slots":[]},"saved":true,
         "pages":[{"id":"5bbbbbbb-0000-0000-0000-000000000001","creator_id":"51111111-1111-1111-1111-111111111111",
           "creator_username":"ash","title":"Starters","tags":[],"layout":"pocket9","published_at":"2026-12-15T08:00:00+00:00",
           "save_count":2,"like_count":0,"is_seed":false,"source_creator_username":null,"filled":0,"owned":0,
           "languages":[],"capacity":9,"grid":{"layout":"pocket9","slots":[]},
           "binder_id":"5aaaaaaa-0000-0000-0000-000000000001"}]}
        """
        let binder = try SupabaseDate.decoder.decode(PublicBinder.self, from: Data(json.utf8))
        XCTAssertEqual(binder.title, "Kanto")
        XCTAssertEqual(binder.saved, true)
        XCTAssertEqual(binder.subtitle, "@ash · 1 page")
        XCTAssertEqual(binder.pages?.first?.binderId, binder.id, "a public page links back to its binder")
    }

    func testDecodesSavedItems() throws {
        let items = try SupabaseDate.decoder.decode(SavedItems.self, from: Data(#"{"pages":[],"binders":[]}"#.utf8))
        XCTAssertTrue(items.isEmpty)
    }
}

final class FixtureSavedTests: XCTestCase {
    func testSaveUnsaveAndList() async throws {
        let discovery = FixtureDiscoveryService()
        let social = FixtureSocialService(discovery: discovery)
        let first = discovery.pages[0]
        let second = discovery.pages[1]

        let saved = try await social.bookmark(first.id, saved: true)
        XCTAssertTrue(saved.saved)
        XCTAssertEqual(saved.saveCount, first.saveCount + 1)
        _ = try await social.bookmark(second.id, saved: true)
        var items = try await social.savedItems()
        XCTAssertEqual(items.pages.map(\.id), [second.id, first.id], "newest save first")

        _ = try await social.bookmark(first.id, saved: false)
        items = try await social.savedItems()
        XCTAssertEqual(items.pages.map(\.id), [second.id])
        let reactions = try await social.reactions(for: [first.id, second.id])
        XCTAssertEqual(reactions.bookmarked, [second.id])

        let isSaved = try await social.bookmarkBinder(FixtureDiscoveryService.binderID, saved: true)
        XCTAssertTrue(isSaved)
        items = try await social.savedItems()
        XCTAssertEqual(items.binders.map(\.id), [FixtureDiscoveryService.binderID])
        XCTAssertNil(items.binders.first?.pages, "saved binders list without their pages")
    }

    func testSampleBinderHoldsTheSamplePages() async throws {
        let discovery = FixtureDiscoveryService()
        let binder = try await discovery.binder(FixtureDiscoveryService.binderID)
        XCTAssertEqual(binder?.pages?.count, discovery.pages.count)
        XCTAssertEqual(binder?.pageCount, discovery.pages.count)
        let none = try await discovery.binder(UUID())
        XCTAssertNil(none)
    }
}

/// Bookmark double that records calls and can fail.
final class FakeBookmarks: SocialService, @unchecked Sendable {
    var error: Error?
    var calls: [Bool] = []
    var copied: Set<UUID> = []

    func like(_ pageID: UUID, liked: Bool) async throws -> LikeResult { LikeResult(liked: liked, likeCount: 0) }
    func save(_ pageID: UUID, copyID: UUID, into binder: BinderPayload) async throws -> SaveResult {
        throw SupabaseError.invalidResponse
    }
    func reactions(for pageIDs: [UUID]) async throws -> PageReactions {
        PageReactions(liked: [], saved: copied, bookmarked: [])
    }
    func notifications() async throws -> [BindleNotification] { [] }
    func markNotificationsRead() async throws {}
    func leaderboard() async throws -> Leaderboard { Leaderboard(month: .now, entries: []) }

    func bookmark(_ pageID: UUID, saved: Bool) async throws -> BookmarkResult {
        calls.append(saved)
        if let error { throw error }
        return BookmarkResult(saved: saved, saveCount: saved ? 8 : 7)
    }
}

@MainActor
final class PageBookmarkModelTests: XCTestCase {
    private let page = FixtureDiscoveryService().pages[0]

    func testSaveThenUnsaveUsesServerCount() async {
        let social = FakeBookmarks()
        let model = PageSocialModel(page: page, social: social)
        await model.toggleBookmark()
        XCTAssertTrue(model.bookmarked)
        XCTAssertEqual(model.saveCount, 8)
        await model.toggleBookmark()
        XCTAssertFalse(model.bookmarked)
        XCTAssertEqual(model.saveCount, 7)
        XCTAssertEqual(social.calls, [true, false])
    }

    func testFailedSaveRevertsAndExplains() async {
        let social = FakeBookmarks()
        social.error = SupabaseError.offline
        let model = PageSocialModel(page: page, social: social)
        await model.toggleBookmark()
        XCTAssertFalse(model.bookmarked)
        XCTAssertEqual(model.saveCount, page.saveCount)
        XCTAssertEqual(model.errorText, "You're offline. Connect to save this page.")
    }

    func testOlderBuildsSayNotAvailable() async {
        // FakeSocial has no bookmark, so the protocol's default answers.
        let model = PageSocialModel(page: page, social: FakeSocial())
        await model.toggleBookmark()
        XCTAssertFalse(model.bookmarked)
        XCTAssertEqual(model.errorText, "Saving isn't available in this build.")
    }
}
