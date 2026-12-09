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

    func testTrigramsMatchPostgres() {
        // pg_trgm: show_trgm('entei') = {"  e"," en","ei ",ent,nte,tei}
        XCTAssertEqual(SearchNormalizer.trigrams("entei"), ["  e", " en", "ent", "nte", "tei", "ei "])
    }

    func testFuzzyMatchForgivesTyposLikeTheBackend() {
        XCTAssertTrue(SearchNormalizer.isFuzzyMatch("entie", name: "Entei"))
        XCTAssertTrue(SearchNormalizer.isFuzzyMatch("entie v", name: "Entei V"))
        XCTAssertTrue(SearchNormalizer.isFuzzyMatch("entie", name: "Entei V"))
        XCTAssertTrue(SearchNormalizer.isFuzzyMatch("charzard", name: "Charizard"))
        XCTAssertFalse(SearchNormalizer.isFuzzyMatch("lugia", name: "Entei V"))
        XCTAssertFalse(SearchNormalizer.isFuzzyMatch("en", name: "Entei"), "too short to judge")
    }

    func testFixtureCatalogFindsTypos() async throws {
        let results = try await FixtureCardCatalog.shared.search(CardSearchRequest(query: "entie", language: nil))
        XCTAssertEqual(Set(results.map(\.name)), ["Entei", "Entei V"])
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

final class CardRefDisplayTests: XCTestCase {
    func testDisplayRarityHidesNoneAndBlank() {
        func card(_ rarity: String?) -> CardRef {
            CardRef(id: "x", name: "Charizard", setName: "30th Classic Collection", number: "001", language: .en, rarity: rarity)
        }
        XCTAssertEqual(card("Rare Holo").displayRarity, "Rare Holo")
        XCTAssertNil(card("None").displayRarity, "TCGdex's literal None is hidden")
        XCTAssertNil(card("none").displayRarity)
        XCTAssertNil(card(" ").displayRarity)
        XCTAssertNil(card(nil).displayRarity)
    }
}

final class CardSearchLayoutTests: XCTestCase {
    func testColumns() {
        XCTAssertEqual(CardSearchLayout.two.columns, 2)
        XCTAssertEqual(CardSearchLayout.three.columns, 3)
        XCTAssertNil(CardSearchLayout.list.columns)
        XCTAssertEqual(CardSearchLayout(rawValue: "three"), .three, "stored choice round-trips")
    }

    func testAccessibilityTextSizesShowTheList() {
        for layout in CardSearchLayout.allCases {
            XCTAssertEqual(layout.effective(accessibilitySize: true), .list)
            XCTAssertEqual(layout.effective(accessibilitySize: false), layout, "the saved choice holds otherwise")
        }
    }
}
