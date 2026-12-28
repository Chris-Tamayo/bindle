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
        _ = try await service { _ in (200, "[]") }.browse(request, interests: ["Lugia"], owned: [])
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
        _ = try await service { _ in (200, "[]") }.browse(BrowseRequest(), interests: [], owned: [])
        let body = try lastBody()
        XCTAssertEqual(body["sort"] as? String, "popular")
        XCTAssertNil(body["species"])
        XCTAssertNil(body["lang"])
        XCTAssertNil(body["layout_filter"])
    }

    func testSendsOwnedCardsOnlyForTheOwnedFilter() async throws {
        _ = try await service { _ in (200, "[]") }
            .browse(BrowseRequest(sort: .owned, ownedOnly: true), interests: [], owned: ["a", "b"])
        XCTAssertEqual(try lastBody()["sort"] as? String, "owned")
        XCTAssertEqual(try lastBody()["owned_ids"] as? [String], ["a", "b"])
        _ = try await service { _ in (200, "[]") }.browse(BrowseRequest(), interests: [], owned: ["a"])
        XCTAssertNil(try lastBody()["owned_ids"])
    }

    func testOwnedFilterNeverFallsBackToEveryPage() async {
        let old = service { $0 == "browse_pages" ? (404, #"{"code":"PGRST202"}"#) : (200, "[]") }
        do {
            _ = try await old.browse(BrowseRequest(sort: .owned, ownedOnly: true), interests: [], owned: ["a"])
            XCTFail("an unfiltered list would pass for pages with your cards")
        } catch {
            XCTAssertEqual(error as? SupabaseError, .server(status: 404))
        }
    }

    func testDecodesPeriodCountsAndTheForYouLabel() async throws {
        let row = """
        [{"id":"5b2f1a3e-0000-4000-8000-000000000001","creator_id":"5b2f1a3e-0000-4000-8000-000000000002",
          "creator_username":"ash","title":"Eeveelutions","tags":[],"layout":"pocket9",
          "published_at":"2026-12-10T00:00:00+00:00","save_count":40,"like_count":9,"is_seed":false,
          "source_creator_username":null,"filled":1,"owned":0,"languages":["en"],"capacity":9,
          "grid":{"layout":"pocket9","slots":[]},"binder_id":null,"period_saves":12,"period_likes":1,"bucket":"personalized"}]
        """
        let pages = try await service { _ in (200, row) }.browse(BrowseRequest(sort: .week), interests: [], owned: [])
        let page = try XCTUnwrap(pages.first)
        XCTAssertTrue(page.isPersonalized)
        XCTAssertEqual(BrowseSort.week.savesLabel(for: page), "12 saves this week")
        XCTAssertEqual(BrowseSort.all.savesLabel(for: page), "12 saves")
        XCTAssertNil(BrowseSort.popular.savesLabel(for: page))
    }

    func testABackendWithoutBrowsePagesStillListsAndSearches() async throws {
        let old = service { $0 == "browse_pages" ? (404, #"{"code":"PGRST202"}"#) : (200, "[]") }
        _ = try await old.browse(BrowseRequest(), interests: [], owned: [])
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.lastPathComponent, "shuffle_feed")
        _ = try await old.browse(BrowseRequest(sort: .newest, species: "Entei"), interests: [], owned: [])
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.lastPathComponent, "pages_with_card")
        XCTAssertEqual(try lastBody()["sort"] as? String, "newest")
    }
}

final class BrowseSortTests: XCTestCase {
    func testMostOwnedIsOnlyOfferedForTheOwnedFilter() {
        XCTAssertFalse(BrowseSort.options(ownedOnly: false).contains(.owned))
        XCTAssertEqual(BrowseSort.options(ownedOnly: true).first, .owned)
    }

    func testAQuietPeriodSaysSo() {
        var page = FixtureDiscoveryService().pages[0]
        XCTAssertEqual(BrowseSort.week.quietNote(for: [page]),
                       "Nobody has saved a collector's page this week yet. These are in Popular order.")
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

    func browse(_ request: BrowseRequest, interests: [String], owned: [String]) async throws -> [PublicPage] {
        requests.append(request)
        self.interests.append(interests)
        if let delay { try await Task.sleep(for: delay) }
        if let error { throw error }
        return try await base.browse(request, interests: interests, owned: owned)
    }
    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] { [] }
    func creator(username: String) async throws -> CreatorProfile? { nil }
    func pages(byCreator id: UUID, limit: Int, offset: Int) async throws -> [PublicPage] { [] }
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

    /// Our server down while the phone is on wifi isn't "You're offline".
    func testServerThatDoesNotAnswerIsNotOffline() async {
        let discovery = RecordingDiscovery()
        discovery.error = SupabaseError.unreachable
        let model = BrowseModel(discovery: discovery)
        await model.run()
        XCTAssertEqual(model.phase, .failed(offline: false))
    }

    func testOnlyAMissingConnectionCountsAsOffline() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let expected: [(URLError.Code, SupabaseError)] = [
            (.notConnectedToInternet, .offline), (.timedOut, .unreachable),
            (.cannotConnectToHost, .unreachable), (.cannotFindHost, .unreachable),
        ]
        for (code, error) in expected {
            StubURLProtocol.handler = { _ in throw URLError(code) }
            do {
                _ = try await http.rpc("browse_pages", bearer: nil)
                XCTFail("expected an error")
            } catch let thrown {
                XCTAssertEqual(thrown as? SupabaseError, error)
            }
        }
    }

    func testInterestsLabelPagesWithoutMovingThem() async {
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery) { ["Umbreon"] }
        await model.run()
        XCTAssertEqual(discovery.interests, [["Umbreon"]])
        XCTAssertEqual(model.pages.filter(\.isPersonalized).map(\.title), ["Eeveelutions"])
        XCTAssertEqual(model.pages.map(\.id), discovery.base.pages.map(\.id))
    }

    // MARK: Owned filter

    /// The card IDs of the first `count` cards on a sample page.
    private func cards(_ count: Int, of title: String) -> [String] {
        let page = FixtureDiscoveryService().pages.first { $0.title == title }
        return (page?.grid.cards ?? []).prefix(count).map(\.id)
    }

    func testOwnedFilterShowsOnlyPagesWithOwnedCardsMostOwnedFirst() async {
        // 1 of 6 on Kanto starters, 4 of 8 on Eeveelutions.
        let mine = Set(cards(1, of: "Kanto starters") + cards(4, of: "Eeveelutions"))
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery, batch: 2, owned: { mine })
        model.sort = .newest
        model.setOwnedOnly(true)
        XCTAssertEqual(model.sort, .owned)
        await model.run()
        XCTAssertEqual(model.pages.map(\.title), ["Eeveelutions", "Kanto starters"])

        model.sort = .popular
        await model.run()
        XCTAssertEqual(model.pages.map(\.title), ["Kanto starters", "Eeveelutions"], "another sort keeps its own order")

        model.sort = .owned
        model.setOwnedOnly(false)
        XCTAssertEqual(model.sort, .newest, "the sort from before comes back")
        await model.run()
        XCTAssertEqual(model.pages.count, 2, "back to batches of every page")
    }

    func testOwnedFilterKeepsLoadingWithTheCardsItStartedWith() async {
        let sample = FixtureDiscoveryService().pages[0]
        let many = PagedDiscovery(total: 1003, sample: sample)
        var mine: Set<String> = ["b", "a"]
        let model = BrowseModel(discovery: many, batch: 50, owned: { mine })
        model.setOwnedOnly(true)
        await model.run()
        XCTAssertEqual(model.pages.count, 50, "a batch at a time")
        mine.insert("c")
        while let last = model.pages.last, model.pages.count < 1003, many.owned.count < 30 {
            await model.loadMoreIfNeeded(current: last)
        }
        XCTAssertEqual(model.pages.count, 1003, "no limit")
        XCTAssertEqual(Set(many.owned), [["a", "b"]])
        await model.refresh()
        XCTAssertEqual(many.owned.last, ["a", "b", "c"], "a refresh takes the cards as they are now")
    }

    func testABatchOfRepeatsDoesNotStopTheList() async {
        let sample = FixtureDiscoveryService().pages[0]
        let shifting = PagedDiscovery(total: 6, sample: sample, repeatsBatchAt: 2)
        let model = BrowseModel(discovery: shifting, batch: 2)
        await model.run()
        await model.loadMoreIfNeeded(current: model.pages[1])
        XCTAssertEqual(model.pages.count, 4, "skips the repeats and loads the batch after")
    }

    func testOwnedFilterWithNothingOwnedAsksForNothingAndLooksAgain() async {
        var mine: Set<String> = []
        let discovery = RecordingDiscovery()
        let model = BrowseModel(discovery: discovery, owned: { mine })
        model.setOwnedOnly(true)
        await model.run()
        XCTAssertEqual(model.phase, .ready)
        XCTAssertTrue(model.pages.isEmpty)
        XCTAssertTrue(model.ownsNothing)
        XCTAssertTrue(discovery.requests.isEmpty)

        mine = Set(cards(1, of: "Eeveelutions"))
        await model.run()
        XCTAssertEqual(model.pages.map(\.title), ["Eeveelutions"], "cards marked owned since then count")
    }
}

/// `total` copies of a page, a batch at a time.
private final class PagedDiscovery: DiscoveryService, @unchecked Sendable {
    let pages: [PublicPage]
    var owned: [[String]] = []

    /// The batch at this offset repeats the first one, as when pages move up while scrolling.
    let repeatsBatchAt: Int?

    init(total: Int, sample: PublicPage, repeatsBatchAt: Int? = nil) {
        self.repeatsBatchAt = repeatsBatchAt
        pages = (0..<total).map { _ in
            PublicPage(
                id: UUID(), creatorId: sample.creatorId, creatorUsername: nil, title: sample.title, tags: [],
                layout: sample.layout, publishedAt: nil, saveCount: 0, likeCount: 0, isSeed: true,
                sourceCreatorUsername: nil, filled: sample.filled, owned: 0, languages: ["en"],
                capacity: sample.capacity, grid: sample.grid
            )
        }
    }

    func browse(_ request: BrowseRequest, interests: [String], owned: [String]) async throws -> [PublicPage] {
        self.owned.append(owned)
        let start = request.offset == repeatsBatchAt ? 0 : request.offset
        return Array(pages.dropFirst(start).prefix(request.limit))
    }
    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] { [] }
    func creator(username: String) async throws -> CreatorProfile? { nil }
    func pages(byCreator id: UUID, limit: Int, offset: Int) async throws -> [PublicPage] { [] }
}
