import XCTest
@testable import Bindle

/// Stubs URLSession responses so the catalog client is tested without a network.
final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var lastBody: Data?

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.lastBody = request.httpBody ?? request.httpBodyStream.map(Self.read)
        do {
            guard let handler = Self.handler else { throw URLError(.unknown) }
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

final class SupabaseCardCatalogTests: XCTestCase {
    private var catalog: SupabaseCardCatalog!
    nonisolated(unsafe) private static var calls = 0

    override func setUp() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        catalog = SupabaseCardCatalog(
            baseURL: URL(string: "https://example.supabase.co")!,
            anonKey: "anon-key",
            session: URLSession(configuration: config),
            retryDelay: .zero
        )
    }

    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    private func respond(status: Int = 200, json: String) {
        StubURLProtocol.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }
    }

    func testSearchSendsRPCAndDecodesRows() async throws {
        respond(json: """
        [{"id":"7f1c","tcgdex_id":"swsh9-022","name":"Entei V","number":"022","language":"en",
          "rarity":null,"image_base":"https://assets.tcgdex.net/en/swsh/swsh9/022","set_id":"s1",
          "set_name":"Brilliant Stars","release_date":"2022-02-25","score":2}]
        """)
        let cards = try await catalog.search(CardSearchRequest(query: "entei", language: .en, setID: nil, limit: 30, offset: 0))

        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.url?.absoluteString, "https://example.supabase.co/rest/v1/rpc/search_cards")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "apikey"), "anon-key")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["query"] as? String, "entei")
        XCTAssertEqual(body["lang"] as? String, "en")
        XCTAssertTrue(body["set_filter"] is NSNull)

        XCTAssertEqual(cards, [CardRef(
            id: "7f1c", tcgdexId: "swsh9-022", name: "Entei V", setName: "Brilliant Stars", number: "022",
            language: .en, rarity: nil, imageBase: "https://assets.tcgdex.net/en/swsh/swsh9/022"
        )])
        XCTAssertEqual(cards.first?.providerId, "swsh9-022")
    }

    func testArtistIsLookedUpByCardID() async throws {
        respond(json: #"[{"artist":"Mitsuhiro Arita"}]"#)
        let id = "7F1C0000-0000-4000-8000-000000000001"
        let card = CardRef(id: id, name: "Charizard", setName: "Base Set", number: "4", language: .en)
        let artist = try await catalog.artist(of: card)

        XCTAssertEqual(artist, "Mitsuhiro Arita")
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "https://example.supabase.co/rest/v1/cards?id=eq.\(id)&select=artist")
        XCTAssertEqual(request.value(forHTTPHeaderField: "apikey"), "anon-key")
    }

    func testArtistIsNilWhenTheCatalogHasNone() async throws {
        respond(json: #"[{"artist":null}]"#)
        let card = CardRef(id: UUID().uuidString, name: "Fire Energy", setName: "Base Set", number: "98", language: .en)
        let artist = try await catalog.artist(of: card)
        XCTAssertNil(artist)
    }

    func testServerErrorIsReported() async {
        respond(status: 500, json: "{}")
        do {
            _ = try await catalog.search(CardSearchRequest())
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? CardCatalogError, .server(status: 500))
        }
    }

    func testServerErrorIsRetriedOnce() async throws {
        Self.calls = 0
        StubURLProtocol.handler = { request in
            Self.calls += 1
            let status = Self.calls == 1 ? 500 : 200
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (response, Data((status == 200 ? "[]" : #"{"code":"57014"}"#).utf8))
        }
        let cards = try await catalog.search(CardSearchRequest(query: "pikachu"))
        XCTAssertEqual(cards, [])
        XCTAssertEqual(Self.calls, 2, "a statement timeout gets one more try")
    }

    func testClientErrorIsNotRetried() async {
        Self.calls = 0
        StubURLProtocol.handler = { request in
            Self.calls += 1
            return (HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!, Data("{}".utf8))
        }
        _ = try? await catalog.search(CardSearchRequest())
        XCTAssertEqual(Self.calls, 1)
    }

    func testOfflineIsReported() async {
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        do {
            _ = try await catalog.search(CardSearchRequest())
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? CardCatalogError, .offline)
        }
    }

    /// On wifi with our server down: not the phone's connection (Chris, 2026-12-28).
    func testServerThatDoesNotAnswerIsNotOffline() async {
        for code in [URLError.Code.timedOut, .cannotConnectToHost, .cannotFindHost, .networkConnectionLost] {
            StubURLProtocol.handler = { _ in throw URLError(code) }
            do {
                _ = try await catalog.search(CardSearchRequest())
                XCTFail("expected an error")
            } catch {
                XCTAssertEqual(error as? CardCatalogError, .unreachable)
            }
        }
    }

    func testMalformedResponseIsReported() async {
        respond(json: "{\"not\":\"a list\"}")
        do {
            _ = try await catalog.search(CardSearchRequest())
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? CardCatalogError, .invalidResponse)
        }
    }

    func testSetsDecodeAndSkipUnknownLanguages() async throws {
        respond(json: """
        [{"id":"a","tcgdex_id":"swsh9","name":"Brilliant Stars","language":"en","release_date":"2022-02-25","total_cards":186},
         {"id":"b","tcgdex_id":"x","name":"Other","language":"fr","release_date":null,"total_cards":null}]
        """)
        let sets = try await catalog.sets(language: nil)
        XCTAssertEqual(sets.map(\.name), ["Brilliant Stars"])
    }

    func testSetPicturesDecode() async throws {
        respond(json: """
        [{"id":"a","tcgdex_id":"sv03.5","name":"151","language":"en","release_date":"2023-09-22","total_cards":207,
          "official_image_url":"https://x.supabase.co/storage/v1/object/public/set-images/en/sv03.5-0a1b2c3d.png",
          "logo_url":"https://assets.tcgdex.net/en/sv/sv03.5/logo","symbol_url":"https://assets.tcgdex.net/univ/sv/sv03.5/symbol",
          "cover_image":"https://assets.tcgdex.net/en/sv/sv03.5/199"},
         {"id":"b","tcgdex_id":"tcgplayer-1","name":"ポケモンカード151","language":"ja","release_date":null,"total_cards":null,
          "logo_url":null,"symbol_url":null,"cover_image":"https://tcgplayer-cdn.tcgplayer.com/product/500"}]
        """)
        let sets = try await catalog.sets(language: nil)
        XCTAssertEqual(
            sets[0].officialImageURL?.absoluteString,
            "https://x.supabase.co/storage/v1/object/public/set-images/en/sv03.5-0a1b2c3d.png"
        )
        XCTAssertNil(sets[1].officialImageURL)
        XCTAssertEqual(sets[0].logoURL?.absoluteString, "https://assets.tcgdex.net/en/sv/sv03.5/logo.png")
        XCTAssertEqual(sets[0].symbolURL?.absoluteString, "https://assets.tcgdex.net/univ/sv/sv03.5/symbol.png")
        XCTAssertEqual(sets[0].coverThumbnailURL?.absoluteString, "https://assets.tcgdex.net/en/sv/sv03.5/199/low.webp")
        XCTAssertEqual(sets[0].detail, "207 cards · 2023")
        XCTAssertNil(sets[1].logoURL)
        XCTAssertEqual(sets[1].coverThumbnailURL?.absoluteString, "https://tcgplayer-cdn.tcgplayer.com/product/500_400w.jpg")
        XCTAssertEqual(sets[1].detail, "")
    }

    func testBackendUsedOnlyWhenConfigured() {
        let configured = AppConfiguration(
            environment: .development, supabaseURL: URL(string: "https://x.supabase.co"), supabaseAnonKey: "k"
        )
        XCTAssertTrue(configured.makeCardCatalog(isUITesting: false) is CachingCardCatalog)
        XCTAssertTrue(configured.makeCardCatalog(isUITesting: true) is FixtureCardCatalog)
        let unconfigured = AppConfiguration(environment: .development, supabaseURL: nil, supabaseAnonKey: nil)
        XCTAssertTrue(unconfigured.makeCardCatalog(isUITesting: false) is FixtureCardCatalog)
    }
}

@MainActor
final class CardSearchModelTests: XCTestCase {
    func testLoadsResultsAndClearsFilters() async {
        let model = CardSearchModel(catalog: FixtureCardCatalog.shared, debounce: .zero)
        model.query = "entei"
        await model.run(debounced: false)
        guard case .loaded(let cards) = model.phase else { return XCTFail("expected results") }
        XCTAssertFalse(cards.isEmpty)

        model.query = "zzzz-no-such-card"
        await model.run(debounced: false)
        XCTAssertEqual(model.phase, .loaded([]))
        XCTAssertTrue(model.hasActiveFilters)
        XCTAssertEqual(model.filterDescription, "EN cards")

        model.clearFilters()
        XCTAssertFalse(model.hasActiveFilters)
    }

    func testPickingASetLoadsEveryCardOfIt() async {
        struct BigSetCatalog: CardCatalog {
            func search(_ request: CardSearchRequest) async throws -> [CardRef] { Array(cards.prefix(request.limit)) }
            func sets(language: CardLanguage?) async throws -> [CardSetSummary] { [] }
            func cards(inSet set: CardSetSummary) async throws -> [CardRef] { cards }
            var cards: [CardRef] {
                (1...102).map { CardRef(id: "c\($0)", name: "Card \($0)", setName: "Big", number: "\($0)", language: .en) }
            }
        }
        let model = CardSearchModel(catalog: BigSetCatalog(), debounce: .zero)
        model.selectedSet = CardSetSummary(id: "Big", name: "Big", language: .en)
        await model.run(debounced: false)
        XCTAssertEqual(model.loadedCards.count, 102)
        model.query = "card"
        await model.run(debounced: false)
        XCTAssertEqual(model.loadedCards.count, 30, "a typed search still asks for one page")
    }

    func testChangingLanguageDropsSetFromOtherLanguage() {
        let model = CardSearchModel(catalog: FixtureCardCatalog.shared)
        model.selectedSet = CardSetSummary(id: "Base Set", name: "Base Set", language: .en)
        model.setLanguage(.ja)
        XCTAssertNil(model.selectedSet)
    }
}
