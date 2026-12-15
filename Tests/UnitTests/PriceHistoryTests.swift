import XCTest
@testable import Bindle

final class PriceHistoryTests: XCTestCase {
    private func point(_ day: String, _ price: Decimal, source: String = "tcgplayer", variant: String = "holofoil") -> PricePoint {
        PricePoint(source: source, variant: variant, day: PricePoint.dayFormat.date(from: day)!, marketPrice: price)
    }

    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    func testDecodesPostgRESTRows() throws {
        let json = Data("""
        [{"source":"tcgplayer","variant":"holofoil","day":"2026-03-31","market_price":61.5},
         {"source":"tcgplayer","variant":"holofoil","day":"2026-12-12","market_price":86}]
        """.utf8)
        let points = try SupabaseDate.decoder.decode([PricePoint].self, from: json)
        XCTAssertEqual(points.map(\.marketPrice), [61.5, 86])
        XCTAssertEqual(points.first?.day, PricePoint.dayFormat.date(from: "2026-03-31"))
        XCTAssertEqual(points.first?.seriesID, "tcgplayer-holofoil")
        XCTAssertThrowsError(try SupabaseDate.decoder.decode(
            [PricePoint].self, from: Data(#"[{"source":"s","variant":"v","day":"soon","market_price":1}]"#.utf8)
        ))
    }

    func testTrendKeepsOneSeriesOldestFirst() throws {
        let points = [
            point("2026-12-12", 86), point("2026-03-31", 60),
            point("2026-06-30", 999, variant: "reverseHolofoil"), point("2026-09-30", 70, source: "cardmarket")
        ]
        let trend = try XCTUnwrap(PriceTrend(points, seriesID: "tcgplayer-holofoil"))
        XCTAssertEqual(trend.points.map(\.marketPrice), [60, 86])
        XCTAssertEqual(trend.values, [60, 86])
        XCTAssertNil(PriceTrend(points, seriesID: "cardmarket-holofoil"), "one day isn't a line")
        XCTAssertNil(PriceTrend([], seriesID: "tcgplayer-holofoil"))
    }

    func testSummaryUpDownAndFlat() throws {
        let rising = try XCTUnwrap(PriceTrend([point("2026-03-31", 60), point("2026-12-12", 86)], seriesID: "tcgplayer-holofoil"))
        XCTAssertEqual(rising.percentChange, 43)
        XCTAssertEqual(rising.summary, "Up 43% since Mar 2026")
        XCTAssertEqual(rising.spokenSummary, "Up 43% since Mar 2026, from $60 to $86")

        let down = try XCTUnwrap(PriceTrend([point("2026-01-31", 10), point("2026-02-28", 9.5)], seriesID: "tcgplayer-holofoil"))
        XCTAssertEqual(down.summary, "Down 5% since Jan 2026")

        let flat = try XCTUnwrap(PriceTrend([point("2026-11-30", 5), point("2026-12-01", 5.02)], seriesID: "tcgplayer-holofoil"))
        XCTAssertEqual(flat.summary, "No change since Nov 2026", "under half a percent rounds to none")
        XCTAssertEqual(PriceTrend.samplingNote, "Daily for the last 7 days, monthly before that.")
    }

    func testHistoryReadsThePublicTableForOnePrinting() async throws {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("[]".utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let id = UUID().uuidString.lowercased()
        var card = CardRef(id: id, name: "Entei", setName: "Neo Revelation", number: "6", language: .en)
        card.variant = "holofoil"

        _ = try await SupabasePriceService(http: http).history(for: card)

        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/rest/v1/price_history")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"), "public data, no user token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "apikey"), "anon")
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["card_id"], "eq.\(id)")
        XCTAssertEqual(query["variant"], "eq.holofoil", "a printing's own history, never a substitute")
        XCTAssertEqual(query["order"], "day.asc")
        XCTAssertEqual(query["select"], "source,variant,day,market_price")
    }

    func testFixtureCardsWithoutACatalogIDAskForNothing() async throws {
        StubURLProtocol.lastRequest = nil
        StubURLProtocol.handler = { _ in XCTFail("no request"); throw URLError(.badURL) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let card = CardRef(id: "neo3-6", name: "Entei", setName: "Neo Revelation", number: "6", language: .en)
        let points = try await SupabasePriceService(http: http).history(for: card)
        XCTAssertTrue(points.isEmpty)
        XCTAssertNil(StubURLProtocol.lastRequest)
        let none = try await NoPriceService().history(for: card)
        XCTAssertTrue(none.isEmpty, "services without history have none")
    }
}
