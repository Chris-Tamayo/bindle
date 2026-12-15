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
