import XCTest
@testable import Bindle

/// Japanese matching and "Which version is it?" (owner, 2026-12-23).
final class ScanVersionsTests: XCTestCase {
    private func card(_ id: String, _ name: String, _ number: String, set: String,
                      language: CardLanguage = .en, nameJa: String? = nil) -> CardRef {
        CardRef(id: id, name: name, setName: set, number: number, language: language, nameJa: nameJa)
    }

    // MARK: Japanese matching

    func testJapaneseNameIsMatchedAgainstThePrintedName() {
        XCTAssertEqual(ScanMatcher.japaneseNameScore("アローラ ナッシー", "アローラナッシー"), 3)
        XCTAssertEqual(ScanMatcher.japaneseNameScore("リザードンex", "リザードン"), 2, "ex is often printed as a logo")
        XCTAssertLessThan(ScanMatcher.japaneseNameScore("ミュウツー", "ミュウ"), 2, "Mewtwo isn't Mew")
        XCTAssertEqual(ScanMatcher.japaneseNameScore("ピカチュウ", "カビゴン"), -1)
        let reading = ScanReading(name: "リザードンex", number: "006", language: .ja)
        XCTAssertEqual(ScanMatcher.nameScore(card("a", "Charizard ex", "006", set: "S", language: .ja), reading.name), 0,
                       "no Japanese name in the catalog: neither for nor against")
    }

    func testSetCodeDecidesBetweenJapaneseSets() {
        let cards = [card("a", "Charizard ex", "006", set: "SV: Battle Master Deck", language: .ja, nameJa: "リザードンex"),
                     card("b", "Charizard ex", "006", set: "SV2a: Pokemon Card 151", language: .ja, nameJa: "リザードンex")]
        let reading = ScanReading(name: "リザードンex", number: "006", total: "165", setCode: "sv2a", language: .ja)
        let ranked = ScanMatcher.rank(cards, for: reading)
        XCTAssertEqual(ranked.first?.card.id, "b")
        XCTAssertTrue(ScanVersions.unsure(in: ranked, for: reading).isEmpty)
        XCTAssertEqual(ScanMatcher.setCodeScore("SV-P Promotional Cards", "SV-P"), 2)
        XCTAssertEqual(ScanMatcher.setCodeScore("Expansion Pack", "SV1a"), 0)
    }

    func testSetCodeIsReadFromTheBottomOfAJapaneseCard() {
        func line(_ text: String, _ y: CGFloat) -> OCRLine { OCRLine(text, box: CGRect(x: 0.1, y: y, width: 0.4, height: 0.03)) }
        let reading = ScanTextParser.parse([line("リザードンex", 0.05), line("HP330", 0.05), line("sv2a 006/165 RR", 0.94)])
        XCTAssertEqual(reading.setCode, "sv2a")
        XCTAssertEqual(reading.number, "006")
        XCTAssertNil(ScanTextParser.parse([line("Pikachu", 0.05), line("SM12 058/102", 0.94)]).setCode, "English cards print none")
    }

    /// Lines Vision really read off card pictures (scripts/scan-check.sh).
    func testJapaneseNamesFromRealMisreads() {
        let read = ["ニャースCX": "ニャースex", "モルペコC": "モルペコex", "リザードン¥.60": "リザードン",
                    "ゴリランダーViAX（m3.30（": "ゴリランダーVMAX", "オーロットEEREAK": "オーロットBREAK",
                    "たねひかるセレビイ": "ひかるセレビイ", "R団のソーナンス": "R団のソーナンス", "Nのゾロアークex": "Nのゾロアークex"]
        for (line, name) in read { XCTAssertEqual(ScanTextParser.cleanJapaneseName(line), name, line) }
        for line in ["HP70円", "NP70G", "HP60C", "TRAINERS", "MM進化", "己進化、リサードから煮化", "サポート", "たわ", "=150*",
                     "全国図産NO.052はけねポケモン高さ：0.4m"] {
            XCTAssertNil(ScanTextParser.cleanJapaneseName(line), line)
        }
        XCTAssertGreaterThanOrEqual(ScanMatcher.japaneseNameScore("ひかるセレビィ", "ひかるセレビイ"), 3)
    }

    func testJapaneseBottomLineMisreads() {
        func reading(_ bottom: String) -> ScanReading {
            func line(_ text: String, _ y: CGFloat) -> OCRLine { OCRLine(text, box: CGRect(x: 0.1, y: y, width: 0.4, height: 0.03)) }
            return ScanTextParser.parse([line("ディンルーCX", 0.05), line("じゅばくのだいち", 0.6), line(bottom, 0.94)])
        }
        XCTAssertEqual(reading("GPSV4o 113/190 RR").setCode, "SV4a")
        XCTAssertEqual(reading("$2a D 068/070u").setCode, "S2a")
        XCTAssertNil(reading("SM8b").number, "a set code, not promo number 8")
        XCTAssertEqual(reading("PRONO D 229/S-P").printedSet, "S-P")
    }

    func testStrayJapaneseOnAnEnglishCardStaysEnglish() {
        let texts = ["BASIC）Rockruff", "B70出", "STRIKE", "When it rubs the rocks on its neck against you,", "ジム", "TG07/TG30"]
        let lines = texts.enumerated().map { index, text in
            OCRLine(text, box: CGRect(x: 0.1, y: 0.05 + 0.15 * CGFloat(index), width: 0.4, height: 0.03))
        }
        XCTAssertFalse(ScanTextParser.looksJapanese(lines))
        XCTAssertEqual(ScanTextParser.cleanName("Keldeo X"), "Keldeo GX")
        XCTAssertEqual(ScanTextParser.cleanName("STAGEZ Vivillon"), "Vivillon")
    }

    func testAnOversizeTwinIsOfferedButNeverAsked() {
        let reading = ScanReading(name: "Charizard GX", number: "SM60")
        let ranked = ScanMatcher.rank([card("big", "Charizard GX (SM Black Star Promos)", "SM60", set: "Jumbo cards"),
                                       card("small", "Charizard GX", "SM60", set: "SM Black Star Promos")], for: reading)
        XCTAssertEqual(ranked.first?.id, "small")
        XCTAssertTrue(ScanVersions.unsure(in: ranked, for: reading).isEmpty)
        XCTAssertEqual(ScanVersions.all(in: ranked, for: reading).count, 2)
    }

    // MARK: Versions

    func testSameArtInTwoSetsAsks() {
        let cards = [card("base1-4", "Charizard", "4", set: "Base Set"), card("base4-4", "Charizard", "4", set: "Base Set 2"),
                     card("x-9", "Charizard", "9", set: "Other")]
        let reading = ScanReading(name: "Charizard", number: "4")
        var ranked = ScanMatcher.rank(cards, for: reading, imageDistances: ["base1-4": 0.42, "base4-4": 0.40])
        XCTAssertEqual(ScanVersions.unsure(in: ranked, for: reading).map(\.card.id), ["base4-4", "base1-4"], "likeliest first")

        ranked = ScanMatcher.rank(cards, for: reading, imageDistances: ["base1-4": 0.9, "base4-4": 0.3])
        XCTAssertTrue(ScanVersions.unsure(in: ranked, for: reading).isEmpty, "clearly different art: the picture decides")
        XCTAssertEqual(ScanVersions.all(in: ranked, for: reading).count, 2, "but it can still be changed")
    }

    func testPrintedSetSizeSkipsTheQuestion() {
        let cards = [card("base1-4", "Charizard", "4", set: "Base Set"), card("base4-4", "Charizard", "4", set: "Base Set 2")]
        let reading = ScanReading(name: "Charizard", number: "4", total: "102")
        let ranked = ScanMatcher.rank(cards, for: reading, setTotals: ["Base Set": [102], "Base Set 2": [130]])
        XCTAssertTrue(ScanVersions.unsure(in: ranked, for: reading).isEmpty)
        XCTAssertEqual(ranked.first?.card.id, "base1-4")
    }

    func testStampedVersionsAskWithThePlainCardFirst() {
        let cards = [card("a2", "Pikachu (Poke Ball Pattern)", "025", set: "SV2a: 151"), card("a1", "Pikachu", "025", set: "SV2a: 151")]
        let reading = ScanReading(name: "Pikachu", number: "025")
        let ranked = ScanVersions.plainFirst(ScanMatcher.rank(cards, for: reading, imageDistances: ["a2": 0.40, "a1": 0.45]))
        XCTAssertEqual(ScanVersions.unsure(in: ranked, for: reading).map(\.card.id), ["a1", "a2"])
    }

    func testAMisreadCardIsNotAVersionQuestion() {
        let cards = [card("a", "Gengar", "5", set: "Fossil"), card("b", "Gengar", "5", set: "Fossil Reprint")]
        XCTAssertTrue(ScanVersions.unsure(in: ScanMatcher.rank(cards, for: ScanReading(name: "Xqzrt", number: "5")),
                                          for: ScanReading(name: "Xqzrt", number: "5")).isEmpty)
    }
}

@MainActor
final class ScanVersionFlowTests: XCTestCase {
    private let catalog = FixtureCardCatalog(cards: [
        CardRef(id: "base1-4", name: "Charizard", setName: "Base Set", number: "4", language: .en),
        CardRef(id: "base4-4", name: "Charizard", setName: "Base Set 2", number: "4", language: .en),
    ])

    func testChoosingAVersionSettlesIt() async {
        let model = ScanModel(catalog: catalog, loadImage: { _ in nil })
        await model.match(ScanReading(name: "Charizard", number: "4"), photo: UIImage())
        guard case .review(let result) = model.phase else { return XCTFail("expected review") }
        XCTAssertEqual(result.unsureVersions.count, 2)
        model.choose(result.versions[1])
        guard case .review(let chosen) = model.phase else { return XCTFail("still reviewing") }
        XCTAssertEqual(chosen.best?.card.id, "base4-4")
        XCTAssertTrue(chosen.unsureVersions.isEmpty, "not asked twice")
        XCTAssertEqual(chosen.versions.count, 2, "still changeable")
    }

    func testAPageScanMarksUnsureVersionsWithoutAsking() async {
        let model = PageScanModel(catalog: catalog, loadImage: { _ in nil })
        await model.match([PocketReading(index: 0, photo: UIImage(), reading: ScanReading(name: "Charizard", number: "4"))])
        XCTAssertEqual(model.pockets[0].chosen?.id, "base1-4")
        XCTAssertTrue(model.pockets[0].versionUnsure)
        XCTAssertEqual(model.reviewCount, 1)
        model.pick(model.pockets[0].versions[1].card, forPocket: 0)
        XCTAssertFalse(model.pockets[0].versionUnsure)
        XCTAssertEqual(model.reviewCount, 0)
        XCTAssertEqual(model.selected.first?.chosen?.id, "base4-4")
    }

    func testTypingJapaneseSearchesJapaneseCards() {
        let model = CardSearchModel(catalog: catalog, language: .en)
        model.query = "リザードン"
        XCTAssertEqual(model.language, .ja)
    }
}
