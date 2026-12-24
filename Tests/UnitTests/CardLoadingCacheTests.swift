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

    /// A 6x4 picture, blue along its top edge and red below.
    private func loadSideways(_ url: String) async throws -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(size: CGSize(width: 6, height: 4), format: format).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 6, height: 4))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 6, height: 1))
        }
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }
        let image = await makeLoader().image(for: try XCTUnwrap(URL(string: url)))
        return try XCTUnwrap(image)
    }

    func testSidewaysCardPhotoIsTurnedUprightWithItsTopOnTheLeft() async throws {
        let image = try await loadSideways("https://tcgplayer-cdn.tcgplayer.com/product/716162_400w.jpg")
        XCTAssertEqual(image.size, CGSize(width: 4, height: 6))
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: 4 * 6 * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: 4, height: 6, bitsPerComponent: 8, bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 4, height: 6))
        let row = 3 * 16
        XCTAssertGreaterThan(pixels[row + 2], pixels[row], "the left edge is the card's blue top")
        XCTAssertGreaterThan(pixels[row + 12], pixels[row + 14], "the right edge is red")
    }

    func testComingSoonPictureCountsAsNoPicture() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // The size TCGplayer serves its "Image Coming Soon" picture at.
        let data = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 229), format: format).pngData { _ in }
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }
        let url = try XCTUnwrap(URL(string: "https://tcgplayer-cdn.tcgplayer.com/product/152868_400w.jpg"))
        let image = await makeLoader().image(for: url)
        XCTAssertNil(image, "the card shows its name instead")
    }

    func testOtherWidePicturesStayAsTheyAre() async throws {
        let logo = try await loadSideways("https://assets.tcgdex.net/en/base/base1/logo.png")
        XCTAssertEqual(logo.size, CGSize(width: 6, height: 4), "set logos are wide on purpose")
    }
}
