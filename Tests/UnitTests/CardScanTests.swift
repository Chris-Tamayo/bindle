import SwiftData
import XCTest
@testable import Bindle

/// Card scan (PRD v1.4 K1): reading name and number from OCR lines, turning
/// them into catalog searches, and ranking the candidates.
final class CardScanParserTests: XCTestCase {
    /// A line at a position on the card (top-left origin, unit square).
    private func line(_ text: String, y: CGFloat, height: CGFloat = 0.03, x: CGFloat = 0.08) -> OCRLine {
        OCRLine(text, box: CGRect(x: x, y: y, width: 0.4, height: height))
    }

    func testModernEnglishCard() {
        let reading = ScanTextParser.parse([
            line("BASIC", y: 0.03, height: 0.02),
            line("Pikachu", y: 0.05, height: 0.045),
            line("HP 60", y: 0.05, height: 0.035, x: 0.7),
            line("Gnaw 10", y: 0.6),
            line("Illus. Mitsuhiro Arita", y: 0.93, height: 0.015),
            line("SVI EN 058/198 •", y: 0.95, height: 0.015),
        ])
        XCTAssertEqual(reading, ScanReading(name: "Pikachu", number: "058", total: "198", language: .en))
        XCTAssertEqual(reading.numberKey, "58")
    }

    func testNameAndHPOnOneLineAndStagePrefix() {
        XCTAssertEqual(ScanTextParser.cleanName("BASIC Pikachu 60 HP"), "Pikachu")
        XCTAssertEqual(ScanTextParser.cleanName("Charizard ex HP330"), "Charizard ex")
        XCTAssertEqual(ScanTextParser.cleanName("STAGE 2 Gengar"), "Gengar")
        XCTAssertEqual(ScanTextParser.cleanName("Mr. Mime"), "Mr. Mime")
        XCTAssertNil(ScanTextParser.cleanName("STAGE 1"))
        XCTAssertNil(ScanTextParser.cleanName("Evolves from Charmeleon"))
        XCTAssertNil(ScanTextParser.cleanName("TRAINER"))
        XCTAssertNil(ScanTextParser.cleanName("60"))
    }

    func testTallestTopLineIsTheName() {
        let lines = [
            line("Evolves from Pichu", y: 0.02, height: 0.015),
            line("Supporter", y: 0.04, height: 0.02),
            line("Raichu", y: 0.06, height: 0.05),
            line("Thunder", y: 0.55, height: 0.06),
        ]
        XCTAssertEqual(ScanTextParser.name(in: lines), "Raichu")
    }

    func testCollectorNumberFormats() {
        func parsed(_ text: String) -> [String?]? {
            ScanTextParser.number(in: text).map { [$0.number, $0.total] }
        }
        XCTAssertEqual(parsed("58/102"), ["58", "102"])
        XCTAssertEqual(parsed("199/165 SIR"), ["199", "165"])
        XCTAssertEqual(parsed("TG05/TG30"), ["TG05", "TG30"])
        XCTAssertEqual(parsed("GG 01 / GG70"), ["GG01", "GG70"])
        XCTAssertEqual(parsed("SV001/SV122"), ["SV001", "SV122"])
        XCTAssertEqual(parsed("045/SV-P"), ["045", "SV-P"])
        XCTAssertEqual(parsed("001/S-P"), ["001", "S-P"])
        XCTAssertEqual(parsed("SWSH001"), ["SWSH001", nil])
        XCTAssertEqual(parsed("SVP EN 045"), ["045", "SVP"])
        XCTAssertEqual(parsed("GSVPEN 167 ★"), ["167", "SVP"])
        XCTAssertEqual(parsed("J MEP EN 100"), ["100", "MEP"])
        XCTAssertEqual(parsed("JI MEPN T00 A"), ["100", "MEP"])
        XCTAssertEqual(parsed("NGSS11"), ["HGSS11", nil])
        XCTAssertEqual(parsed("D SWSHT18"), ["SWSH118", nil])
        XCTAssertEqual(parsed("SWS4042"), ["SWSH042", nil])
        XCTAssertNil(parsed("HP 60"), "a bare number is HP or damage, not the card number")
        XCTAssertNil(parsed("Attach 1 Energy"))
    }

    func testCommonDigitMisreadsAreFixed() {
        XCTAssertEqual(ScanTextParser.number(in: "O58/1O2")?.number, "058")
        XCTAssertEqual(ScanTextParser.number(in: "O58/1O2")?.total, "102")
        XCTAssertEqual(ScanTextParser.number(in: "l99/l65")?.number, "199")
        XCTAssertEqual(ScanTextParser.number(in: "TG0l/TG30")?.number, "TG01")
    }

    func testJapaneseCard() {
        let reading = ScanTextParser.parse([
            line("たね", y: 0.03, height: 0.02),
            line("ピカチュウ", y: 0.05, height: 0.045),
            line("HP 70", y: 0.05, height: 0.035, x: 0.7),
            line("025/165 C", y: 0.95, height: 0.015),
        ])
        XCTAssertEqual(reading.name, "ピカチュウ")
        XCTAssertEqual(reading.number, "025")
        XCTAssertEqual(reading.language, .ja)
        XCTAssertEqual(ScanTextParser.parse([line("045/SV-P", y: 0.95)]).language, .ja, "a Japanese promo code")
    }

    func testNumberKeys() {
        XCTAssertEqual(ScanText.numberKey("058"), "58")
        XCTAssertEqual(ScanText.numberKey("TG05"), "TG5")
        XCTAssertEqual(ScanText.numberKey("SWSH001"), "SWSH1")
        XCTAssertEqual(ScanText.numberKey("100"), "100")
        XCTAssertEqual(ScanText.numberKey("0"), "0")
        XCTAssertEqual(ScanText.numberValue("SWSH001"), 1)
    }

    /// "SVP EN 167 ★" as page photos often read it: apart, or the code missed.
    func testAPromosNumberIsReadWithoutItsCode() {
        func corner(_ texts: [String]) -> ScanReading {
            ScanTextParser.parse([OCRLine("Flareon", box: CGRect(x: 0.2, y: 0.03, width: 0.3, height: 0.05)),
                                  OCRLine("90", box: CGRect(x: 0.8, y: 0.7, width: 0.05, height: 0.04))]
                + texts.enumerated().map { OCRLine($1, box: CGRect(x: 0.06 + 0.1 * Double($0), y: 0.93, width: 0.09, height: 0.02)) })
        }
        XCTAssertEqual(corner(["SVP EN", "167 *"]).number, "167")
        XCTAssertEqual(corner(["SVP EN", "167 *"]).printedSet, "SVP")
        XCTAssertEqual(corner(["G", "167"]).number, "167")
        XCTAssertNil(corner(["G", "167"]).printedSet)
        XCTAssertNil(corner(["©2025 Pokemon"]).number)
        XCTAssertNil(corner([]).number, "damage isn't a number")
        XCTAssertEqual(corner(["PRE EN 033/131"]).number, "033")
    }

    func testAPromoCodeFindsItsSet() {
        let reading = ScanReading(name: "Flareon", number: "167", total: "SVP")
        XCTAssertEqual(ScanMatcher.requests(for: reading).prefix(2).map(\.query), ["flareon 167", "svp 167"])
        XCTAssertEqual(ScanMatcher.setCodeScore("SVP Black Star Promos", reading.printedSet), 2)
        XCTAssertEqual(ScanMatcher.setCodeScore("Evolving Skies", reading.printedSet), 0)
    }
}

final class CardScanMatcherTests: XCTestCase {
    private func card(_ id: String, _ name: String, _ number: String, set: String, language: CardLanguage = .en) -> CardRef {
        CardRef(id: id, name: name, setName: set, number: number, language: language)
    }

    func testRequestsSearchNameAndNumberThenNameAlone() {
        let reading = ScanReading(name: "Pikachu", number: "058", total: "102", language: .en)
        XCTAssertEqual(ScanMatcher.requests(for: reading).map(\.query), ["pikachu 058", "pikachu 58", "pikachu"])
        XCTAssertTrue(ScanMatcher.requests(for: reading).allSatisfy { $0.language == .en && $0.limit == 100 })
    }

    func testJapaneseCardSearchesByNameThenSetCodeThenNumber() {
        let reading = ScanReading(name: "ピカチュウ", number: "025", total: "165", language: .ja)
        XCTAssertEqual(ScanMatcher.requests(for: reading).map(\.query),
                       ["ピカチュウ 025", "ピカチュウ 25", "ピカチュウ", "025", "25"])
        XCTAssertEqual(ScanMatcher.requests(for: reading).first?.language, .ja)
        let coded = ScanReading(name: "アローラ ガラガラ", number: "025", total: "165", setCode: "SV2a", language: .ja)
        XCTAssertEqual(ScanMatcher.requests(for: coded).prefix(4).map(\.query),
                       ["アローラガラガラ 025", "アローラガラガラ 25", "sv2a 025", "sv2a 25"])
    }

    func testNumberDecidesBetweenSameNameCards() {
        let reading = ScanReading(name: "Pikachu", number: "58", total: "102", language: .en)
        let ranked = ScanMatcher.rank([
            card("sv03.5-025", "Pikachu", "25", set: "151"),
            card("base1-58", "Pikachu", "58", set: "Base Set"),
            card("base1-60", "Pikachu ex", "60", set: "Other"),
        ], for: reading, setTotals: ["Base Set": [102], "151": [165, 207]])
        XCTAssertEqual(ranked.map(\.card.id), ["base1-58", "sv03.5-025", "base1-60"])
        XCTAssertEqual(ranked.first?.score, 7, "name 3 + number 3 + set size 1")
        XCTAssertGreaterThanOrEqual(ranked.first?.score ?? 0, ScanMatcher.confidentScore)
    }

    func testSetSizeSplitsSameNameAndNumber() {
        let reading = ScanReading(name: "Pikachu", number: "58", total: "102")
        let ranked = ScanMatcher.rank([
            card("a-58", "Pikachu", "58", set: "Legendary Collection"),
            card("base1-58", "Pikachu", "58", set: "Base Set"),
        ], for: reading, setTotals: ["Base Set": [102], "Legendary Collection": [110]])
        XCTAssertEqual(ranked.first?.card.id, "base1-58")
    }

    func testPictureBreaksTextTies() {
        // Same name and number in two sets, neither size known: the closer picture wins.
        let reading = ScanReading(name: "Charizard", number: "4")
        let cards = [card("base1-4", "Charizard", "4", set: "Base Set"),
                     card("base4-4", "Charizard", "4", set: "Base Set 2")]
        XCTAssertEqual(ScanMatcher.rank(cards, for: reading, imageDistances: ["base1-4": 0.9, "base4-4": 0.4]).first?.card.id,
                       "base4-4")
        XCTAssertEqual(ScanMatcher.rank(cards, for: reading).first?.card.id, "base1-4", "no pictures: catalog order")
        // The picture never beats a better text match.
        let wrongNumber = card("x-5", "Charizard", "5", set: "Other")
        XCTAssertEqual(ScanMatcher.rank([wrongNumber, cards[0]], for: reading, imageDistances: ["x-5": 0.01]).first?.card.id,
                       "base1-4")
    }

    func testMisreadNameStillMatchesOnNumber() {
        let reading = ScanReading(name: "Gengor", number: "094", total: "165")
        let ranked = ScanMatcher.rank([
            card("sv03.5-094", "Gengar", "94", set: "151"),
            card("base3-5", "Gengar", "5", set: "Fossil"),
        ], for: reading)
        XCTAssertEqual(ranked.first?.card.id, "sv03.5-094")
    }

    func testDuplicatesAreDropped() {
        let pikachu = card("base1-58", "Pikachu", "58", set: "Base Set")
        XCTAssertEqual(ScanMatcher.rank([pikachu, pikachu], for: ScanReading(name: "Pikachu")).count, 1)
    }

    func testPromoNumbersMatchWithOrWithoutPrefix() {
        let reading = ScanReading(number: "SWSH001")
        XCTAssertEqual(ScanMatcher.numberScore("SWSH001", reading), 3)
        XCTAssertEqual(ScanMatcher.numberScore("SWSH01", reading), 3)
        XCTAssertEqual(ScanMatcher.numberScore("1", reading), 1.5)
        XCTAssertEqual(ScanMatcher.numberScore("2", reading), -1)
    }
}

/// The scan flow against the bundled catalog, without Vision.
@MainActor
final class ScanModelTests: XCTestCase {
    func testReadingFindsTheCardAndReviewNeverAutoAdds() async {
        let model = ScanModel(catalog: FixtureCardCatalog.shared, loadImage: { _ in nil })
        await model.match(ScanReading(name: "Pikachu", number: "058", total: "102"), photo: UIImage())
        guard case .review(let result) = model.phase else { return XCTFail("expected review, got \(model.phase)") }
        XCTAssertEqual(result.best?.card.id, "base1-58")
        XCTAssertTrue(result.isConfident)
        XCTAssertTrue(result.alternatives.contains { $0.card.id == "sv03.5-025" }, "the other Pikachu is offered")
        XCTAssertEqual(model.addedCount, 0, "nothing is added until confirmed")

        model.choose(result.alternatives[0])
        guard case .review(let chosen) = model.phase else { return XCTFail("still reviewing") }
        XCTAssertEqual(chosen.best?.card.id, result.alternatives[0].card.id)

        model.added(to: "page")
        model.next()
        XCTAssertEqual(model.phase, .camera)
        XCTAssertEqual(model.addedCount, 1, "running count for a stack")
    }

    func testNothingReadIsNoMatchWithSearchHint() async {
        let model = ScanModel(catalog: FixtureCardCatalog.shared, loadImage: { _ in nil })
        await model.match(ScanReading(), photo: UIImage())
        guard case .noMatch = model.phase else { return XCTFail("expected no match") }
        await model.match(ScanReading(name: "Zzzzzz"), photo: UIImage())
        guard case .noMatch = model.phase else { return XCTFail("an unknown name matches nothing") }
        XCTAssertEqual(model.searchHint, "Zzzzzz")
    }

    func testJapaneseCardMatchesByNumber() async {
        let model = ScanModel(catalog: FixtureCardCatalog.shared, loadImage: { _ in nil })
        await model.match(ScanReading(name: "ミュウex", number: "151", total: "165", language: .ja), photo: UIImage())
        guard case .review(let result) = model.phase else { return XCTFail("expected review") }
        XCTAssertEqual(result.best?.card.id, "SV2a-151")
    }

    func testSearchedCardIsReviewedToo() {
        let model = ScanModel(catalog: FixtureCardCatalog.shared)
        let card = CardRef(id: "base1-4", name: "Charizard", setName: "Base Set", number: "4", language: .en)
        model.picked(card)
        guard case .review(let result) = model.phase else { return XCTFail("expected review") }
        XCTAssertEqual(result.best?.card, card)
    }

    func testDescribeSaysWhatWasRead() {
        XCTAssertEqual(ScanView.describe(ScanReading(name: "Pikachu", number: "58", total: "102")), "Read “Pikachu” and 58/102.")
        XCTAssertEqual(ScanView.describe(ScanReading()), "No name or number could be read.")
    }
}

/// When a card becomes owned it leaves the wishlist (owner, 2026-12-12).
@MainActor
final class OwnedMoveTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let charizard = CardRef(id: "base1-4", name: "Charizard", setName: "Base Set", number: "4", language: .en)

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func wishlist() -> [CardRef] {
        ((try? context.fetch(FetchDescriptor<WishlistItem>())) ?? []).compactMap(\.card)
    }

    func testSplitExactAndOtherPrintings() {
        var holo = charizard
        holo.variant = "holo"
        let items: [(id: UUID, card: CardRef)] = [(UUID(), charizard), (UUID(), holo),
                                                  (UUID(), CardRef(id: "x", name: "X", setName: "S", number: "1", language: .en))]
        let split = OwnedMoveRules.split(items: items, owned: [charizard])
        XCTAssertEqual(split.exact, [items[0].id])
        XCTAssertEqual(split.loose, [items[1].id], "the holo is asked about, not removed")
    }

    func testOwnedCardLeavesWishlistAndUndoPutsItBack() {
        WishlistActions(context: context).add(charizard)
        let move = OwnedMoves(context: context).cardsBecameOwned([charizard])
        XCTAssertEqual(move.removed.count, 1)
        XCTAssertTrue(wishlist().isEmpty)
        OwnedMoves(context: context).undo(move)
        XCTAssertEqual(wishlist(), [charizard])
    }

    func testScanFillsWantedPocketExactPrintingFirst() throws {
        let store = BinderStore(context: context)
        let binder = store.createBinder(title: "Kanto")
        let older = store.addPage(to: binder, title: "Holo page")
        let newer = store.addPage(to: binder, title: "Starters")
        var holo = charizard
        holo.variant = "holo"
        var grid = older.grid
        grid.setCard(charizard, at: 0, state: .wanted)
        older.grid = grid
        older.updatedAt = .distantPast
        grid = newer.grid
        grid.setCard(holo, at: 2, state: .wanted)
        newer.grid = grid
        WishlistActions(context: context).add(charizard)

        let moves = OwnedMoves(context: context)
        let slots = moves.wantedSlots(for: charizard)
        XCTAssertEqual(slots.map(\.pageTitle), ["Holo page", "Starters"], "exact printing first, even on an older page")
        XCTAssertEqual(slots.map(\.isExactPrinting), [true, false])

        let move = moves.markOwned(try XCTUnwrap(slots.first))
        XCTAssertEqual(older.grid.slots[0].state, .owned)
        XCTAssertTrue(wishlist().isEmpty, "and it left the wishlist")
        XCTAssertEqual(OwnedMoveFeedback(card: charizard, move: move).message, "Moved Charizard to Owned")

        moves.undo(move)
        XCTAssertEqual(older.grid.slots[0].state, .wanted, "undo puts the pocket back to wanted")
        XCTAssertEqual(wishlist(), [charizard])
    }

    func testMarkingObtainedFromWishlistClearsMatchingItems() {
        let store = BinderStore(context: context)
        let page = store.addPage(to: store.createBinder(title: "B"))
        var grid = page.grid
        grid.setCard(charizard, at: 0, state: .wanted)
        page.grid = grid
        WishlistActions(context: context).add(charizard)
        let entry = WishlistEntry(source: .slot(pageID: page.id, index: 0), card: charizard,
                                  pageTitle: page.title, binderTitle: "B", addedAt: .now)
        WishlistActions(context: context).markObtained(entry)
        XCTAssertEqual(page.grid.slots[0].state, .owned)
        XCTAssertTrue(wishlist().isEmpty)
    }
}
