import XCTest
@testable import Bindle

final class CardSearchTests: XCTestCase {
    func testNormalizationIgnoresCaseAccentsAndPunctuation() {
        XCTAssertEqual(SearchNormalizer.normalize("Flabébé #069!"), "flabebe 069")
        XCTAssertEqual(SearchNormalizer.normalize("Mr. Mime"), "mr mime")
        XCTAssertEqual(SearchNormalizer.normalize("  Ho-Oh  "), "hooh")
    }

    func testMatching() {
        XCTAssertTrue(SearchNormalizer.matches("entei", in: "Entei V Brilliant Stars 22"))
        XCTAssertTrue(SearchNormalizer.matches("char 151", in: "Charizard ex 151 6"))
        XCTAssertTrue(SearchNormalizer.matches("", in: "anything"))
        XCTAssertFalse(SearchNormalizer.matches("lugia", in: "Entei V"))
    }

    func testFixtureCatalogLoadsAndFiltersByLanguage() async throws {
        let catalog = FixtureCardCatalog.shared
        XCTAssertFalse(catalog.cards.isEmpty, "cards.json should be bundled")
        let entei = try await catalog.search(CardSearchRequest(query: "entei", language: .en))
        XCTAssertFalse(entei.isEmpty)
        XCTAssertTrue(entei.allSatisfy { $0.language == .en && $0.name.contains("Entei") })
        let japanese = try await catalog.search(CardSearchRequest(query: "", language: .ja))
        XCTAssertFalse(japanese.isEmpty)
        XCTAssertTrue(japanese.allSatisfy { $0.language == .ja })
    }

    func testFixtureCatalogSetFilterAndPaging() async throws {
        let catalog = FixtureCardCatalog.shared
        let sets = try await catalog.sets(language: .en)
        let baseSet = try XCTUnwrap(sets.first { $0.name == "Base Set" })
        let inBase = try await catalog.search(CardSearchRequest(query: "", language: .en, setID: baseSet.id, limit: 100))
        XCTAssertFalse(inBase.isEmpty)
        XCTAssertTrue(inBase.allSatisfy { $0.setName == "Base Set" })
        let page = try await catalog.search(CardSearchRequest(query: "", language: nil, limit: 5, offset: 5))
        XCTAssertEqual(page.count, 5)
        XCTAssertEqual(page.first?.id, catalog.cards[5].id)
    }

    func testMissingFixtureFileGivesEmptyCatalog() async throws {
        let catalog = FixtureCardCatalog(bundle: Bundle(for: CardSearchTests.self))
        let results = try await catalog.search(CardSearchRequest(query: "", language: nil))
        XCTAssertTrue(results.isEmpty)
    }
}
