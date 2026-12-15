import XCTest
@testable import Bindle

final class WeeklyThemeTests: XCTestCase {
    func testDecodesServerRow() throws {
        let json = """
        [{"id":"5b2f1a3e-0000-4000-8000-000000000001","tag":"eevee-week","title":"Eeveelutions week",
          "prompt":"Eevee and friends.","starts_at":"2026-12-14T00:00:00+00:00","ends_at":"2026-12-21T00:00:00+00:00",
          "page_count":3,"is_current":true}]
        """
        let themes = try SupabaseDate.decoder.decode([WeeklyTheme].self, from: Data(json.utf8))
        XCTAssertEqual(themes.first?.tag, "eevee-week")
        XCTAssertEqual(themes.first?.pageCount, 3)
        XCTAssertEqual(themes.first?.isCurrent, true)
        XCTAssertEqual(themes.first?.hashtag, "#eevee-week")
    }

    func testLabelsAndJoiningTags() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14)))
        let theme = WeeklyTheme(
            id: UUID(), tag: "eevee", title: "Eeveelutions", prompt: "", startsAt: start,
            endsAt: start.addingTimeInterval(7 * 86_400), pageCount: 0, isCurrent: true
        )
        XCTAssertEqual(theme.dateRange(calendar: calendar), "Dec 14 – Dec 20", "the last day is inclusive")
        XCTAssertEqual(theme.pageCountLabel, "No pages yet")
        XCTAssertEqual(theme.tags(adding: ["vintage"]), ["vintage", "eevee"])
        XCTAssertEqual(theme.tags(adding: ["eevee"]), ["eevee"], "never added twice")
    }

    func testFixtureThemesRunThisWeekAndLastWeek() async throws {
        let now = Date(timeIntervalSince1970: 1_797_000_000)
        let service = FixtureThemeService(now: now)
        let themes = try await service.themes(limit: 8)
        XCTAssertEqual(themes.map(\.isCurrent), [true, false])
        let current = try XCTUnwrap(themes.first)
        XCTAssertTrue(current.startsAt <= now && now < current.endsAt)
        XCTAssertEqual(themes[1].endsAt, current.startsAt)
        let pages = try await service.pages(in: current, sort: .saves)
        XCTAssertEqual(pages.map(\.title), ["Eeveelutions"])
        XCTAssertEqual(current.pageCount, 1)
        let current2 = await service.currentTheme()
        XCTAssertEqual(current2?.id, current.id)
    }

    func testNoThemeWhenTheBackendHasNone() async {
        let failing = FailingThemeService()
        let none = await failing.currentTheme()
        XCTAssertNil(none, "a backend without the themes migration shows no theme")
        let empty = await NoThemeService().currentTheme()
        XCTAssertNil(empty)
    }

    func testSupabaseCallsTheThemeFunctions() async throws {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("[]".utf8))
        }
        defer { StubURLProtocol.handler = nil }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let service = SupabaseThemeService(http: http) { nil }
        _ = try await service.themes(limit: 8)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/recent_themes")
        let theme = WeeklyTheme(
            id: UUID(), tag: "eevee", title: "Eeveelutions", prompt: "", startsAt: .now, endsAt: .now, pageCount: 0, isCurrent: true
        )
        _ = try await service.pages(in: theme, sort: .newest)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/theme_pages")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["sort"] as? String, "newest")
        XCTAssertEqual(body["theme"] as? String, theme.id.uuidString)
    }

    @MainActor
    func testThemePagesModelLoadsPagesAndEarlierThemes() async throws {
        let service = FixtureThemeService()
        let found = await service.currentTheme()
        let current = try XCTUnwrap(found)
        let model = ThemePagesModel(theme: current, service: service)
        await model.load()
        let expected = try await service.pages(in: current, sort: .saves)
        XCTAssertEqual(model.phase, .loaded(expected))
        XCTAssertEqual(model.earlier.map(\.tag), ["starters"])
    }
}

private struct FailingThemeService: ThemeService {
    func themes(limit: Int) async throws -> [WeeklyTheme] { throw SupabaseError.server(status: 404) }
    func pages(in theme: WeeklyTheme, sort: ThemeSort) async throws -> [PublicPage] { throw SupabaseError.server(status: 404) }
}
