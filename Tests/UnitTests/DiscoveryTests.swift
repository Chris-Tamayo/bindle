import XCTest
@testable import Bindle

final class DiscoveryDecodingTests: XCTestCase {
    func testPublicPageDecodesServerRow() throws {
        let json = """
        [{"id":"bbbbbbbb-0000-0000-0000-000000000001","creator_id":"11111111-1111-1111-1111-111111111111",
          "creator_username":"ash","title":"Legendary beasts","tags":["beasts"],"layout":"pocket9",
          "published_at":"2026-12-09T10:00:00.123456+00:00","save_count":3,"like_count":50,"is_seed":false,
          "source_creator_username":null,"filled":3,"owned":2,"languages":["en"],"capacity":9,
          "grid":{"layout":"pocket9","slots":[
            {"card":{"id":"c1","name":"Entei","setName":"S","number":"1","language":"en"},"state":"owned"},
            {"card":null,"state":"empty"}]},
          "score":7.2,"matching_cards":1}]
        """
        let pages = try SupabaseDate.decoder.decode([PublicPage].self, from: Data(json.utf8))
        let page = try XCTUnwrap(pages.first)
        XCTAssertEqual(page.creatorLabel, "@ash")
        XCTAssertEqual(page.progress.label, "2/3 owned")
        XCTAssertEqual(page.languageLabel, "EN")
        XCTAssertEqual(page.countsLabel, "3 saves · 50 likes")
        XCTAssertEqual(page.matchingCards, 1)
        XCTAssertEqual(page.grid.cards.first?.name, "Entei")
    }

    func testSeedPagesAreLabeledHonestly() {
        let seed = FixtureDiscoveryService().pages.first!
        XCTAssertTrue(seed.isSeed)
        XCTAssertEqual(seed.creatorLabel, "MyBinder picks")
        XCTAssertEqual(seed.saveCount, 0, "no fake engagement on seed pages")
        XCTAssertEqual(seed.likeCount, 0)
    }

    func testSpeciesNameStripsPrintingSuffixes() {
        XCTAssertEqual(SpeciesName.from(cardName: "Entei V"), "Entei")
        XCTAssertEqual(SpeciesName.from(cardName: "Charizard ex"), "Charizard")
        XCTAssertEqual(SpeciesName.from(cardName: "Umbreon VMAX"), "Umbreon")
        XCTAssertEqual(SpeciesName.from(cardName: "Mr. Mime"), "Mr. Mime")
        XCTAssertEqual(SpeciesName.from(cardName: "V"), "V")
    }

    func testFixtureSearchByCard() async throws {
        let discovery = FixtureDiscoveryService()
        let entei = try await discovery.pages(PageSearchRequest(match: .species("Entei")))
        XCTAssertEqual(entei.map(\.title), ["Legendary beasts"])
        let partial = try await discovery.pages(PageSearchRequest(match: .species("Ente")))
        XCTAssertTrue(partial.isEmpty, "species matches whole words")
        let japanese = try await discovery.pages(PageSearchRequest(match: .species("ピカチュウ"), language: .ja))
        XCTAssertEqual(japanese.count, 1)
    }
}

final class SupabaseDiscoveryTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    func testPagesWithCardSendsFilters() async throws {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("[]".utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let discovery = SupabaseDiscoveryService(http: http) { nil }

        _ = try await discovery.pages(PageSearchRequest(
            match: .species("Entei"), sort: .likes, language: .ja, layout: .pocket12, completeOnly: true
        ))

        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/pages_with_card")
        XCTAssertEqual(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "apikey"), "anon")
        XCTAssertNil(
            StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"),
            "publishable keys are not JWTs and never go in Authorization"
        )
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["species"] as? String, "Entei")
        XCTAssertEqual(body["sort"] as? String, "likes")
        XCTAssertEqual(body["lang"] as? String, "ja")
        XCTAssertEqual(body["layout_filter"] as? String, "pocket12")
        XCTAssertEqual(body["complete"] as? Bool, true)
        XCTAssertNil(body["card"])
    }
}

/// Discovery double that counts calls and can fail.
final class CountingDiscovery: DiscoveryService, @unchecked Sendable {
    let base = FixtureDiscoveryService()
    var feedCalls: [[UUID]] = []
    var error: Error?
    var delay: Duration?

    func feed(seen: [UUID], interests: [String], limit: Int) async throws -> [PublicPage] {
        feedCalls.append(seen)
        if let delay { try await Task.sleep(for: delay) }
        if let error { throw error }
        return try await base.feed(seen: seen, interests: interests, limit: limit)
    }
    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] {
        if let error { throw error }
        return try await base.pages(request)
    }
    func creator(username: String) async throws -> CreatorProfile? { nil }
    func pages(byCreator id: UUID) async throws -> [PublicPage] { [] }
}

@MainActor
final class FeedModelTests: XCTestCase {
    func testLoadsAndNeverRepeatsInSession() async {
        let discovery = CountingDiscovery()
        let model = FeedModel(discovery: discovery, batch: 2)
        await model.start()
        XCTAssertEqual(model.pages.count, 2)
        XCTAssertEqual(model.phase, .ready)

        await model.loadMoreIfNeeded(current: model.pages[1])
        XCTAssertEqual(discovery.feedCalls.last?.count, 2, "sends the pages already shown")
        XCTAssertEqual(Set(model.pages.map(\.id)).count, model.pages.count, "no duplicates")
    }

    func testCancelledCallerStillLoadsFeed() async {
        let discovery = CountingDiscovery()
        discovery.delay = .milliseconds(200)
        let model = FeedModel(discovery: discovery)
        let caller = Task { await model.start() }
        try? await Task.sleep(for: .milliseconds(20))
        caller.cancel()
        await caller.value
        XCTAssertEqual(model.phase, .ready, "a cancelled view task must not fail the feed")
        XCTAssertFalse(model.pages.isEmpty)
    }

    func testOfflineShowsRetryState() async {
        let discovery = CountingDiscovery()
        discovery.error = SupabaseError.offline
        let model = FeedModel(discovery: discovery)
        await model.start()
        XCTAssertEqual(model.phase, .failed(offline: true))

        discovery.error = nil
        await model.refresh()
        XCTAssertEqual(model.phase, .ready)
        XCTAssertFalse(model.pages.isEmpty)
    }
}

@MainActor
final class PageSearchModelTests: XCTestCase {
    func testEmptyQueryIsIdle() async {
        let model = PageSearchModel(discovery: FixtureDiscoveryService())
        XCTAssertNil(model.request)
        await model.run(debounce: .zero)
        XCTAssertEqual(model.phase, .idle)
    }

    func testSpeciesSearchAndFilters() async {
        let model = PageSearchModel(discovery: FixtureDiscoveryService())
        model.species = "Entei"
        await model.run(debounce: .zero)
        guard case .loaded(let pages) = model.phase else { return XCTFail("expected results") }
        XCTAssertEqual(pages.map(\.title), ["Legendary beasts"])

        model.completeOnly = true
        await model.run(debounce: .zero)
        XCTAssertEqual(model.phase, .loaded([]))
        XCTAssertEqual(model.filterDescription, "complete pages")
        model.clearFilters()
        XCTAssertFalse(model.hasFilters)
    }

    func testMixedPageShowsUnderBothLanguages() async throws {
        let cards = FixtureCardCatalog.shared.cards
        var grid = PageGrid(layout: .pocket9)
        grid.setCard(try XCTUnwrap(cards.first { $0.name == "Entei" }), at: 0, state: .owned)
        grid.setCard(try XCTUnwrap(cards.first { $0.language == .ja }), at: 1, state: .owned)
        func page(_ languages: [String]) -> PublicPage {
            PublicPage(
                id: UUID(), creatorId: UUID(), creatorUsername: "ash", title: languages.joined(), tags: [],
                layout: "pocket9", publishedAt: nil, saveCount: 0, likeCount: 0, isSeed: false,
                sourceCreatorUsername: nil, filled: 2, owned: 2, languages: languages, capacity: 9, grid: grid
            )
        }
        let mixed = page(["ja", "en"])
        XCTAssertEqual(mixed.languageLabel, "EN + JP")
        XCTAssertTrue(mixed.isMixedLanguage)
        XCTAssertFalse(page(["en"]).isMixedLanguage)

        let discovery = FixtureDiscoveryService(pages: [mixed, page(["en"])])
        func titles(_ language: CardLanguage?) async throws -> [String] {
            try await discovery.pages(PageSearchRequest(match: .species("Entei"), language: language)).map(\.title)
        }
        let english = try await titles(.en)
        let japanese = try await titles(.ja)
        XCTAssertEqual(english, ["jaen", "en"])
        XCTAssertEqual(japanese, ["jaen"])
    }

    func testPagesWithCardStartsOnAllLanguages() throws {
        let card = try XCTUnwrap(FixtureCardCatalog.shared.cards.first { $0.language == .ja })
        XCTAssertNil(PagesWithCardList.makeModel(for: card, discovery: FixtureDiscoveryService()).language)
    }

    func testExactPrintingOverridesSpecies() {
        let model = PageSearchModel(discovery: FixtureDiscoveryService())
        model.species = "Entei"
        model.exactCardID = "neo3-6"
        XCTAssertEqual(model.request?.match, .exact("neo3-6"))
    }
}
