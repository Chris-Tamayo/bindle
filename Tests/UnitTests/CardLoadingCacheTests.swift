import UIKit
import XCTest
@testable import Bindle

/// Counts calls so tests can see which answers came from the cache.
private actor CountingCatalog: CardCatalog {
    private(set) var searchCalls = 0
    private(set) var setCalls = 0
    var failNext = false

    func setFailNext(_ value: Bool) { failNext = value }

    func search(_ request: CardSearchRequest) async throws -> [CardRef] {
        searchCalls += 1
        if failNext {
            failNext = false
            throw CardCatalogError.offline
        }
        return [CardRef(id: request.query, name: request.query, setName: "Set", number: "1", language: .en)]
    }

    func sets(language: CardLanguage?) async throws -> [CardSetSummary] {
        setCalls += 1
        return [CardSetSummary(id: "s", name: "Set", language: language ?? .en)]
    }
}

final class CachingCardCatalogTests: XCTestCase {
    func testRepeatedSearchIsServedFromCache() async throws {
        let base = CountingCatalog()
        let catalog = CachingCardCatalog(base: base)
        let request = CardSearchRequest(query: "pikachu")
        let first = try await catalog.search(request)
        let second = try await catalog.search(request)
        XCTAssertEqual(first, second)
        let calls = await base.searchCalls
        XCTAssertEqual(calls, 1)
        _ = try await catalog.search(CardSearchRequest(query: "pikachu", language: .ja))
        let afterOtherLanguage = await base.searchCalls
        XCTAssertEqual(afterOtherLanguage, 2, "a different request is its own entry")
    }

    func testFailuresAreNotCached() async throws {
        let base = CountingCatalog()
        await base.setFailNext(true)
        let catalog = CachingCardCatalog(base: base)
        let request = CardSearchRequest(query: "eevee")
        do {
            _ = try await catalog.search(request)
            XCTFail("expected offline")
        } catch {}
        let results = try await catalog.search(request)
        XCTAssertEqual(results.first?.name, "eevee")
    }

    func testEntriesExpire() async throws {
        let base = CountingCatalog()
        let catalog = CachingCardCatalog(base: base, lifetime: .zero)
        _ = try await catalog.sets(language: .en)
        _ = try await catalog.sets(language: .en)
        let calls = await base.setCalls
        XCTAssertEqual(calls, 2)
    }

    func testOldestSearchIsDroppedWhenFull() async throws {
        let base = CountingCatalog()
        let catalog = CachingCardCatalog(base: base, maxSearches: 2)
        for query in ["a", "b", "c"] { _ = try await catalog.search(CardSearchRequest(query: query)) }
        _ = try await catalog.search(CardSearchRequest(query: "c"))
        _ = try await catalog.search(CardSearchRequest(query: "a"))
        let calls = await base.searchCalls
        XCTAssertEqual(calls, 4, "c was cached, a had been dropped")
    }
}

@MainActor
final class CardImageLoaderTests: XCTestCase {
    nonisolated(unsafe) private static var requests = 0

    override func tearDown() {
        StubURLProtocol.handler = nil
        Self.requests = 0
    }

    private func makeLoader() -> CardImageLoader {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return CardImageLoader(session: URLSession(configuration: config))
    }

    private static func png() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    func testImageIsKeptInMemoryAfterFirstLoad() async {
        let data = Self.png()
        StubURLProtocol.handler = { request in
            Self.requests += 1
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }
        let loader = makeLoader()
        let url = URL(string: "https://assets.tcgdex.net/en/base/base1/4/low.webp")!
        XCTAssertNil(loader.cachedImage(for: url))
        let image = await loader.image(for: url)
        XCTAssertNotNil(image)
        XCTAssertNotNil(loader.cachedImage(for: url), "available synchronously for the next cell")
        _ = await loader.image(for: url)
        XCTAssertEqual(Self.requests, 1)
    }

    func testServerErrorGivesNilAndIsNotCached() async {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, Data())
        }
        let loader = makeLoader()
        let url = URL(string: "https://assets.tcgdex.net/en/missing/low.webp")!
        let image = await loader.image(for: url)
        XCTAssertNil(image)
        XCTAssertNil(loader.cachedImage(for: url))
    }
}
