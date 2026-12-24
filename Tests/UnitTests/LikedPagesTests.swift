import XCTest
@testable import Bindle

/// Profile › Liked and search in Collection › Saved (owner, 2026-12-23).
@MainActor
final class LikedPagesModelTests: XCTestCase {
    private let discovery = FixtureDiscoveryService()

    func testNewestLikeFirstAndUnlikedPagesLeave() async throws {
        let social = FixtureSocialService(discovery: discovery)
        let (first, second) = (discovery.pages[0], discovery.pages[1])
        _ = try await social.like(first.id, liked: true)
        _ = try await social.like(second.id, liked: true)
        let model = LikedPagesModel(social: social)
        XCTAssertNil(model.pages)
        await model.load()
        XCTAssertEqual(model.pages?.map(\.id), [second.id, first.id])

        _ = try await social.like(second.id, liked: false)
        await model.load()
        XCTAssertEqual(model.pages?.map(\.id), [first.id])
    }

    func testLoadsInBatchesAndSkipsPagesNoLongerPublic() async throws {
        let social = FixtureSocialService(discovery: discovery)
        // Newest first: page 1, two private pages, page 0.
        _ = try await social.like(discovery.pages[0].id, liked: true)
        _ = try await social.like(UUID(), liked: true)
        _ = try await social.like(UUID(), liked: true)
        _ = try await social.like(discovery.pages[1].id, liked: true)
        let model = LikedPagesModel(social: social, batch: 1)
        await model.load()
        XCTAssertEqual(model.pages?.map(\.id), [discovery.pages[1].id])
        await model.loadMore()
        XCTAssertEqual(model.pages?.map(\.id), [discovery.pages[1].id, discovery.pages[0].id],
                       "private pages in between don't end the list")
        await model.load()
        XCTAssertEqual(model.pages?.count, 2, "reloading keeps what was showing")
    }

    func testFailureShowsOnlyWhenNothingLoaded() async {
        let model = LikedPagesModel(social: OfflineLikes())
        await model.load()
        XCTAssertNil(model.pages)
        XCTAssertTrue(model.failed)
    }
}

private struct OfflineLikes: SocialService {
    func like(_ pageID: UUID, liked: Bool) async throws -> LikeResult { throw SupabaseError.offline }
    func save(_ pageID: UUID, copyID: UUID, into binder: BinderPayload) async throws -> SaveResult { throw SupabaseError.offline }
    func reactions(for pageIDs: [UUID]) async throws -> PageReactions { .none }
    func notifications() async throws -> [BindleNotification] { [] }
    func markNotificationsRead() async throws {}
    func leaderboard() async throws -> Leaderboard { throw SupabaseError.offline }
    func likedPageIDs() async throws -> [UUID] { throw SupabaseError.offline }
}

/// The requests Liked sends: always as the signed-in user, whose own rows are
/// all that page_likes returns.
final class LikedPagesRequestTests: XCTestCase {
    private var social: SupabaseSocialService!

    override func setUp() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(
            baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config)
        )
        social = SupabaseSocialService(http: http) { "user-token" }
    }

    override func tearDown() { StubURLProtocol.handler = nil }

    private func answer(_ json: String) {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
        }
    }

    func testLikedIDsAreReadAsTheSignedInUser() async throws {
        let id = UUID()
        answer(#"[{"page_id":"\#(id.uuidString)"}]"#)
        let ids = try await social.likedPageIDs()
        XCTAssertEqual(ids, [id])
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.url?.path, "/rest/v1/page_likes")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer user-token")
    }

    func testPagesKeepTheOrderAskedForAndDropMissingOnes() async throws {
        let (first, second, gone) = (UUID(), UUID(), UUID())
        func row(_ id: UUID) -> String {
            """
            {"id":"\(id.uuidString)","creator_id":"\(UUID().uuidString)","creator_username":"ash","title":"Starters","tags":[],
             "layout":"pocket9","published_at":"2026-12-15T08:00:00+00:00","save_count":2,"like_count":1,"is_seed":false,
             "source_creator_username":null,"filled":0,"owned":0,"languages":[],"capacity":9,
             "grid":{"layout":"pocket9","slots":[]},"binder_id":null}
            """
        }
        answer("[\(row(second)),\(row(first))]")
        let pages = try await social.publicPages([first, gone, second])
        XCTAssertEqual(pages.map(\.id), [first, second])
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/public_page_cards")
    }
}

final class SavedSearchTests: XCTestCase {
    func testMatchesCardsTitlesAndCreators() throws {
        let discovery = FixtureDiscoveryService()
        let binder = try XCTUnwrap(discovery.sampleBinder)
        let items = SavedItems(pages: discovery.pages, binders: [binder])
        XCTAssertEqual(items.matching(""), items)
        XCTAssertEqual(items.matching("Lugia").pages.map(\.title), ["Legendary beasts"], "by card")
        XCTAssertEqual(items.matching("Eeveelutions").pages.map(\.title), ["Eeveelutions"], "by title")
        XCTAssertEqual(items.matching("Starter picks").binders.map(\.id), [binder.id])
        XCTAssertTrue(items.matching("zzzz").isEmpty)
    }
}
