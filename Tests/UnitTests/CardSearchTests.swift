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

    func testFixtureCatalogLoadsAndFiltersByLanguage() {
        let catalog = FixtureCardCatalog.shared
        XCTAssertFalse(catalog.cards.isEmpty, "cards.json should be bundled")
        let entei = catalog.search("entei", language: .en)
        XCTAssertFalse(entei.isEmpty)
        XCTAssertTrue(entei.allSatisfy { $0.language == .en && $0.name.contains("Entei") })
        let japanese = catalog.search("", language: .ja)
        XCTAssertFalse(japanese.isEmpty)
        XCTAssertTrue(japanese.allSatisfy { $0.language == .ja })
    }

    func testMissingFixtureFileGivesEmptyCatalog() {
        let catalog = FixtureCardCatalog(bundle: Bundle(for: CardSearchTests.self))
        XCTAssertTrue(catalog.search("", language: nil).isEmpty)
    }
}
