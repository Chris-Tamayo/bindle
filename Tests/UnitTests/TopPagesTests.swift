import XCTest
@testable import Bindle

final class TopPagesTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    private func stubbedHTTP(status: Int, body: String) -> SupabaseHTTP {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
    }

    func testCallsTopPagesAndDecodesPeriodCounts() async throws {
        let row = """
        [{"id":"5b2f1a3e-0000-4000-8000-000000000001","creator_id":"5b2f1a3e-0000-4000-8000-000000000002",
          "creator_username":"ash","title":"Eeveelutions","tags":[],"layout":"pocket9",
          "published_at":"2026-12-10T00:00:00+00:00","save_count":40,"like_count":9,"is_seed":false,
          "source_creator_username":null,"filled":1,"owned":0,"languages":["en"],"capacity":9,
          "grid":{"layout":"pocket9","slots":[]},"score":1.0,"period_saves":12,"period_likes":1}]
        """
        let service = SupabaseTopPagesService(http: stubbedHTTP(status: 200, body: row)) { nil }
        let pages = try await service.topPages(.month, limit: 50)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/top_pages")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["period"] as? String, "month")
        XCTAssertEqual(body["page_size"] as? Int, 50)
        XCTAssertEqual(pages.first?.periodSaves, 12)
        XCTAssertEqual(pages.first?.periodLabel(.month), "12 saves this month · 1 like")
        XCTAssertEqual(pages.first?.periodLabel(.all), "12 saves · 1 like")
    }

    func testNewPagesCallsNewPagesWithPaging() async throws {
        let service = SupabaseTopPagesService(http: stubbedHTTP(status: 200, body: "[]")) { nil }
        let pages = try await service.newPages(limit: 20, offset: 40)
        XCTAssertTrue(pages.isEmpty)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/new_pages")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["page_size"] as? Int, 20)
        XCTAssertEqual(body["page_offset"] as? Int, 40)
        let missing = SupabaseTopPagesService(http: stubbedHTTP(status: 404, body: #"{"code":"PGRST202"}"#)) { nil }
        let missingAvailable = await missing.isNewAvailable()
        XCTAssertFalse(missingAvailable, "no new_pages yet: Discover leaves New out")
        let noNew = await UnavailableTopPagesService().isNewAvailable()
        XCTAssertFalse(noNew)
    }

    func testUnavailableOnlyWhenTheBackendLacksIt() async {
        let missing = SupabaseTopPagesService(http: stubbedHTTP(status: 404, body: #"{"code":"PGRST202"}"#)) { nil }
        let missingAvailable = await missing.isAvailable()
        XCTAssertFalse(missingAvailable, "no top_pages function yet: Discover leaves Top out")
        let present = SupabaseTopPagesService(http: stubbedHTTP(status: 200, body: "[]")) { nil }
        let presentAvailable = await present.isAvailable()
        XCTAssertTrue(presentAvailable, "an empty list still shows Top")
        let offline = OfflineTop()
        let offlineAvailable = await offline.isAvailable()
        XCTAssertTrue(offlineAvailable, "offline isn't missing")
    }

    @MainActor
    func testModelLoadsEachPeriodAndKeepsThem() async {
        let service = CountingTop()
        let model = TopPagesModel(service: service)
        await model.load()
        guard case .loaded(let week) = model.phase else { return XCTFail("week loads") }
        XCTAssertEqual(week.first?.periodSaves, week.count)
        model.period = .all
        await model.load()
        model.period = .week
        await model.load()
        XCTAssertEqual(service.calls, [.week, .all], "a period loaded once isn't fetched again")
        await model.load(refresh: true)
        XCTAssertEqual(service.calls.last, .week)
    }

    @MainActor
    func testModelShowsOffline() async {
        let model = TopPagesModel(service: OfflineTop())
        await model.load()
        XCTAssertEqual(model.phase, .failed(offline: true))
    }
}

private struct OfflineTop: TopPagesService {
    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage] { throw SupabaseError.offline }
}

private final class CountingTop: TopPagesService, @unchecked Sendable {
    var calls: [TopPeriod] = []
    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage] {
        calls.append(period)
        return try await FixtureTopPagesService().topPages(period, limit: limit)
    }
}

@MainActor
final class RankedFeedModelTests: XCTestCase {
    func testPagesUntilAShortBatchAndRanksInOrder() async {
        let calls = Calls()
        let all = FixtureDiscoveryService().pages
        XCTAssertEqual(all.count, 5)
        let model = RankedFeedModel(batch: 2) { offset, limit in
            await calls.add(offset)
            return Array(all.dropFirst(offset).prefix(limit))
        }
        await model.start()
        XCTAssertEqual(model.pages.count, 2)
        XCTAssertEqual(model.phase, .ready)
        await model.loadMoreIfNeeded(current: model.pages[1])
        await model.loadMoreIfNeeded(current: model.pages[3])
        XCTAssertEqual(model.pages.map(\.id), all.map(\.id))
        await model.loadMoreIfNeeded(current: model.pages[4])
        let offsets = await calls.offsets
        XCTAssertEqual(offsets, [0, 2, 4], "a short batch ends the list")
        XCTAssertEqual(model.rank(of: all[3]), 4)
    }

    func testWeekLoadsOnceFromTopThisWeek() async {
        let model = RankedFeedModel.week(FixtureTopPagesService())
        await model.start()
        XCTAssertFalse(model.pages.isEmpty)
        XCTAssertEqual(model.rank(of: model.pages[0]), 1)
        XCTAssertNotNil(model.pages[0].periodSaves)
    }

    func testAQuietWeekIsFilledWithUnrankedPicks() async {
        let all = FixtureDiscoveryService().pages
        var ranked = all[0]
        ranked.periodSaves = 2
        ranked.periodLikes = 1
        let model = RankedFeedModel.week(WeekWithPicks(ranked: [ranked], picks: Array(all.dropFirst())))
        await model.start()
        XCTAssertEqual(model.pages.map(\.id), all.map(\.id), "ranked pages first, then picks")
        XCTAssertEqual(model.weekCaption(for: model.pages[0]), "#1 · 2 saves this week · 1 like")
        XCTAssertEqual(model.weekCaption(for: model.pages[1]), "Picked by MyBinder, not ranked")
        XCTAssertEqual(model.pages[1].creatorLabel, "MyBinder picks")
    }

    func testABusyWeekHasNoPicksAndMissingPicksAreFine() async {
        let page = FixtureDiscoveryService().pages[0]
        let busy = RankedFeedModel.week(WeekWithPicks(ranked: Array(repeating: page, count: 10), picks: nil))
        await busy.start()
        XCTAssertEqual(busy.phase, .ready)
        let quiet = RankedFeedModel.week(WeekWithPicks(ranked: [page], picks: nil))
        await quiet.start()
        XCTAssertEqual(quiet.phase, .ready, "a backend without discover_picks still shows the ranking")
        XCTAssertEqual(quiet.pages.map(\.id), [page.id])
    }

    func testNewIsNewestFirst() async {
        let model = RankedFeedModel.new(FixtureTopPagesService())
        await model.start()
        let dates = model.pages.compactMap(\.publishedAt)
        XCTAssertEqual(dates, dates.sorted(by: >))
    }

    func testOfflineThenRetry() async {
        let fail = Flag()
        let model = RankedFeedModel(batch: 2) { _, _ in
            if await fail.isOn { throw SupabaseError.offline }
            return []
        }
        await fail.set(true)
        await model.start()
        XCTAssertEqual(model.phase, .failed(offline: true))
        await fail.set(false)
        await model.refresh()
        XCTAssertEqual(model.phase, .ready)
        XCTAssertTrue(model.pages.isEmpty, "an empty list is ready, not failed")
    }
}

/// `picks` nil: a backend without discover_picks.
private struct WeekWithPicks: TopPagesService {
    let ranked: [PublicPage]
    let picks: [PublicPage]?
    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage] { ranked }
    func picks(limit: Int) async throws -> [PublicPage] {
        XCTAssertEqual(limit, 10 - ranked.count, "only fills the gap")
        guard let picks else { throw SupabaseError.server(status: 404) }
        return Array(picks.prefix(limit))
    }
}

private actor Calls {
    var offsets: [Int] = []
    func add(_ offset: Int) { offsets.append(offset) }
}

private actor Flag {
    var isOn = false
    func set(_ value: Bool) { isOn = value }
}
