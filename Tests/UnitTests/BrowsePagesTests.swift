import XCTest
@testable import Bindle

final class BrowsePagesServiceTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    private func service(_ respond: @escaping (String) -> (Int, String)) -> SupabaseDiscoveryService {
        StubURLProtocol.handler = { request in
            let (status, body) = respond(request.url!.lastPathComponent)
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        return SupabaseDiscoveryService(http: http) { nil }
    }

    private func lastBody() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
    }

    func testSendsSearchSortFiltersAndPaging() async throws {
        let request = BrowseRequest(sort: .month, species: "Entei", language: .ja, layout: .pocket12, limit: 20, offset: 40)
        _ = try await service { _ in (200, "[]") }.browse(request, interests: ["Lugia"])
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/browse_pages")
        let body = try lastBody()
        XCTAssertEqual(body["sort"] as? String, "month")
        XCTAssertEqual(body["species"] as? String, "Entei")
        XCTAssertEqual(body["lang"] as? String, "ja")
        XCTAssertEqual(body["layout_filter"] as? String, "pocket12")
        XCTAssertEqual(body["interests"] as? [String], ["Lugia"])
        XCTAssertEqual(body["page_size"] as? Int, 20)
        XCTAssertEqual(body["page_offset"] as? Int, 40)
    }

    func testLeavesOutWhatIsNotAskedFor() async throws {
        _ = try await service { _ in (200, "[]") }.browse(BrowseRequest(), interests: [])
        let body = try lastBody()
        XCTAssertEqual(body["sort"] as? String, "popular")
        XCTAssertNil(body["species"])
        XCTAssertNil(body["lang"])
        XCTAssertNil(body["layout_filter"])
    }

    func testDecodesPeriodCountsAndTheForYouLabel() async throws {
        let row = """
        [{"id":"5b2f1a3e-0000-4000-8000-000000000001","creator_id":"5b2f1a3e-0000-4000-8000-000000000002",
          "creator_username":"ash","title":"Eeveelutions","tags":[],"layout":"pocket9",
          "published_at":"2026-12-10T00:00:00+00:00","save_count":40,"like_count":9,"is_seed":false,
          "source_creator_username":null,"filled":1,"owned":0,"languages":["en"],"capacity":9,
          "grid":{"layout":"pocket9","slots":[]},"binder_id":null,"period_saves":12,"period_likes":1,"bucket":"personalized"}]
        """
        let pages = try await service { _ in (200, row) }.browse(BrowseRequest(sort: .week), interests: [])
        let page = try XCTUnwrap(pages.first)
        XCTAssertTrue(page.isPersonalized)
        XCTAssertEqual(BrowseSort.week.savesLabel(for: page), "12 saves this week")
        XCTAssertEqual(BrowseSort.all.savesLabel(for: page), "12 saves")
        XCTAssertNil(BrowseSort.popular.savesLabel(for: page))
    }

    func testABackendWithoutBrowsePagesStillListsAndSearches() async throws {
        let old = service { $0 == "browse_pages" ? (404, #"{"code":"PGRST202"}"#) : (200, "[]") }
        _ = try await old.browse(BrowseRequest(), interests: [])
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.lastPathComponent, "shuffle_feed")
        _ = try await old.browse(BrowseRequest(sort: .newest, species: "Entei"), interests: [])
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.lastPathComponent, "pages_with_card")
        XCTAssertEqual(try lastBody()["sort"] as? String, "newest")
    }
}

final class BrowseSortTests: XCTestCase {
    func testAQuietPeriodSaysSo() {
        var page = FixtureDiscoveryService().pages[0]
        XCTAssertEqual(
            BrowseSort.week.quietNote(for: [page]),
            "Nobody has saved a collector's page this week yet. These are in Popular order."
        )
        XCTAssertEqual(BrowseSort.all.quietNote(for: [page]), "Nobody has saved a collector's page yet. These are in Popular order.")
        XCTAssertNil(BrowseSort.popular.quietNote(for: [page]))
        XCTAssertNil(BrowseSort.week.quietNote(for: []))
        page.periodSaves = 0 // ranked by its likes
        XCTAssertNil(BrowseSort.week.quietNote(for: [page]))
    }
}

/// Discovery double that records what was asked for, and can fail or be slow.
private final class RecordingDiscovery: DiscoveryService, @unchecked Sendable {
    let base = FixtureDiscoveryService()
    var requests: [BrowseRequest] = []
    var interests: [[String]] = []
    var error: Error?
    var delay: Duration?

    func browse(_ request: BrowseRequest, interests: [String]) async throws -> [PublicPage] {
        requests.append(request)
        self.interests.append(interests)
        if let delay { try await Task.sleep(for: delay) }
        if let error { throw error }
        return try await base.browse(request, interests: interests)
    }
    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] { [] }
    func creator(username: String) async throws -> CreatorProfile? { nil }
    func pages(byCreator id: UUID) async throws -> [PublicPage] { [] }
}

@MainActor
final class BrowseModelTests: XCTestCase {
    func testOpensOnPopularWithEveryPage() async {
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery)
        await model.run()
        XCTAssertEqual(discovery.requests, [BrowseRequest()])
        XCTAssertEqual(model.pages.count, 5)
        XCTAssertEqual(model.phase, .ready)
    }

    func testPagesUntilAShortBatchWithoutRepeats() async {
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery, batch: 2)
        await model.run()
        await model.loadMoreIfNeeded(current: model.pages[1])
        await model.loadMoreIfNeeded(current: model.pages[3])
        await model.loadMoreIfNeeded(current: model.pages[4])
        XCTAssertEqual(discovery.requests.map(\.offset), [0, 2, 4], "a short batch ends the list")
        XCTAssertEqual(model.pages.map(\.id), discovery.base.pages.map(\.id))
    }

    func testComingBackKeepsThePages() async {
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery)
        await model.run()
        await model.run()
        XCTAssertEqual(discovery.requests.count, 1)
    }

    func testSearchFiltersAndSortWorkTogether() async {
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery)
        model.text = " Entei "
        model.sort = .month
        model.language = .en
        await model.run(debounce: .zero)
        XCTAssertEqual(discovery.requests.last, BrowseRequest(sort: .month, species: "Entei", language: .en))
        XCTAssertEqual(model.pages.map(\.title), ["Legendary beasts"])

        model.layout = .pocket4
        await model.run()
        XCTAssertEqual(model.phase, .ready)
        XCTAssertTrue(model.pages.isEmpty)
        XCTAssertTrue(model.hasFilters)
        model.clearFilters()
        await model.run()
        XCTAssertEqual(model.pages.map(\.title), ["Legendary beasts"], "clearing filters keeps the search")
    }

    func testAnOlderSlowAnswerIsDropped() async {
        let discovery = RecordingDiscovery()
        discovery.delay = .milliseconds(200)
        let model = BrowseModel(discovery: discovery)
        let slow = Task { await model.run() }
        try? await Task.sleep(for: .milliseconds(50))
        discovery.delay = nil
        model.language = .ja
        await model.run()
        await slow.value
        XCTAssertEqual(model.pages.map(\.title), ["ポケモンカード151"])
    }

    func testCancelledCallerStillLoads() async {
        let discovery = RecordingDiscovery()
        discovery.delay = .milliseconds(200)
        let model = BrowseModel(discovery: discovery)
        let caller = Task { await model.run() }
        try? await Task.sleep(for: .milliseconds(20))
        caller.cancel()
        await caller.value
        XCTAssertEqual(model.phase, .ready, "a cancelled view task must not fail Discover")
        XCTAssertFalse(model.pages.isEmpty)
    }

    func testOfflineThenRetryAndAFailedRefreshKeepsPages() async {
        let discovery = RecordingDiscovery()
        discovery.error = SupabaseError.offline
        let model = BrowseModel(discovery: discovery)
        await model.run()
        XCTAssertEqual(model.phase, .failed(offline: true))

        discovery.error = nil
        await model.refresh()
        XCTAssertEqual(model.phase, .ready)

        discovery.error = SupabaseError.offline
        await model.refresh()
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.pages.count, 5)
    }

    func testInterestsLabelPagesWithoutMovingThem() async {
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery) { ["Umbreon"] }
        await model.run()
        XCTAssertEqual(discovery.interests, [["Umbreon"]])
        XCTAssertEqual(model.pages.filter(\.isPersonalized).map(\.title), ["Eeveelutions"])
        XCTAssertEqual(model.pages.map(\.id), discovery.base.pages.map(\.id))
    }
}
