import XCTest
@testable import Bindle

/// PRD v1.4 B: Standard, Master and Grand Master master sets.
final class SetTierTests: XCTestCase {
    private func card(_ number: String, _ variants: [String]?) -> CardRef {
        CardRef(id: "sv-\(number)", name: "Card \(number)", setName: "Test", number: number, language: .en, variants: variants)
    }

    private var cards: [CardRef] {
        [
            card("2", ["reverse", "normal"]),
            card("1", ["holo"]),
            card("3", ["normal", "reverse", "reverse-pokeball", "w-promo", "normal-stamp-set-logo"]),
            card("4", nil),
        ]
    }

    func testStandardIsOneOfEveryCardInAnyPrinting() {
        let slots = SetTier.standard.slots(for: cards)
        XCTAssertEqual(slots.map(\.number), ["1", "2", "3", "4"])
        XCTAssertTrue(slots.allSatisfy { $0.variant == nil && $0.variants == nil })
    }

    func testDecksThatShareNumbersKeepTheCatalogOrder() {
        func classic(_ name: String, _ number: String) -> CardRef {
            CardRef(id: name, name: name, setName: "Trading Card Game Classic", number: number, language: .en)
        }
        let decks = [classic("Bulbasaur", "001"), classic("Ivysaur", "002"), classic("Charmander", "001"), classic("Charmeleon", "002")]
        XCTAssertEqual(SetTier.standard.slots(for: decks).map(\.name), ["Bulbasaur", "Ivysaur", "Charmander", "Charmeleon"])
        let mirrors = [classic("Ivysaur", "002"), classic("Bulbasaur", "001"), classic("Bulbasaur (Mirror Holofoil)", "001")]
        XCTAssertEqual(SetTier.standard.slots(for: mirrors).map(\.number), ["001", "001", "002"], "a mirror printing isn't another card")
    }

    func testMasterIsEveryPackPrintingInSetOrder() {
        let slots = SetTier.master.slots(for: cards)
        XCTAssertEqual(slots.map { "\($0.number) \($0.variant ?? "any")" }, [
            "1 holo", "2 normal", "2 reverse", "3 normal", "3 reverse", "3 reverse-pokeball", "4 any",
        ], "a card without printing data still gets one slot")
    }

    func testGrandMasterAddsPrintingsFromOutsidePacks() {
        let slots = SetTier.grandMaster.slots(for: cards)
        XCTAssertEqual(slots.filter { $0.number == "3" }.compactMap(\.variant),
                       ["normal", "reverse", "reverse-pokeball", "w-promo", "normal-stamp-set-logo"])
        XCTAssertEqual(slots.count, 9)
    }

    func testLabelsAndPrintingKeys() {
        let reverse = card("2", ["reverse"]).printing("reverse")
        XCTAssertEqual(reverse.subtitle, "Test #2 · Reverse Holo")
        XCTAssertEqual(reverse.printingKey, "sv-2#reverse")
        XCTAssertEqual(card("2", nil).printingKey, "sv-2")
        XCTAssertEqual(CardVariant.label("reverse-pokeball"), "Poké Ball Reverse")
        XCTAssertEqual(CardVariant.label("normal-stamp-set-logo"), "Normal Stamp Set Logo")
        XCTAssertTrue(SetTier.hasPrintingData(cards))
        XCTAssertFalse(SetTier.hasPrintingData([card("1", nil), card("2", [])]))
    }

    func testSlotsDropTheCatalogPrintingList() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("1", ["holo", "reverse"]), at: 0)
        XCTAssertNil(grid.slots[0].card?.variants)
    }

    func testDashboardShowsEachTierSeparately() {
        var grid = PageGrid(layout: .pocket12)
        for (index, slot) in SetTier.grandMaster.slots(for: cards).enumerated() {
            // Own the normal printing of card 2 and the W Promo of card 3.
            let owned = (slot.number == "2" && slot.variant == "normal") || slot.variant == "w-promo"
            grid.setCard(slot, at: index, state: owned ? .owned : .wanted)
        }
        let page = WishlistPage(id: UUID(), title: "Test", binderTitle: "Test set", grid: grid, updatedAt: .now)
        let dashboard = BinderDashboard(pages: [page], prices: [:], completeSet: .init(name: "Test", language: .en, tier: .grandMaster))
        let tallies = dashboard.completeSetInfo?.tierTallies.map { "\($0.tier.title) \($0.tally.label)" }
        XCTAssertEqual(tallies, ["Standard 2 of 4 · 50%", "Master 1 of 7 · 14%", "Grand Master 2 of 9 · 22%"])
        XCTAssertEqual(dashboard.completeSetInfo?.tally.label, "2 of 9 · 22%", "cost and headline use the chosen tier")
    }

    func testPriceReferenceAsksForThePrinting() {
        let reverse = card("2", nil).printing("reverse")
        XCTAssertEqual(reverse.priceReference["variant"], "reverse")
        XCTAssertEqual(reverse.priceReference["key"], "sv-2#reverse")
        XCTAssertNil(card("2", nil).priceReference["variant"])
    }
}
