import SwiftData
import XCTest
@testable import Bindle

final class CustomMasterSetTests: XCTestCase {
    private func card(_ id: String, _ name: String, set: String, number: String, language: CardLanguage = .en) -> CardRef {
        CardRef(id: id, name: name, setName: set, number: number, language: language, variants: ["normal", "reverse"])
    }

    private func set(_ name: String, _ date: String?, language: CardLanguage = .en) -> CardSetSummary {
        CardSetSummary(id: name, name: name, language: language, releaseDate: date)
    }

    func testNamesMatchAsWholeWords() {
        let pikachu = ["Pikachu"]
        XCTAssertTrue(CustomMasterSet.matches("Pikachu", species: pikachu, language: .en))
        XCTAssertTrue(CustomMasterSet.matches("Pikachu ex", species: pikachu, language: .en))
        XCTAssertTrue(CustomMasterSet.matches("Ash's Pikachu", species: pikachu, language: .en))
        XCTAssertTrue(CustomMasterSet.matches("Pikachu & Zekrom-GX", species: pikachu, language: .en))
        XCTAssertTrue(CustomMasterSet.matches("pikachu v", species: pikachu, language: .en), "any case")
        XCTAssertFalse(CustomMasterSet.matches("Raichu", species: pikachu, language: .en))
        XCTAssertFalse(CustomMasterSet.matches("Mewtwo", species: ["Mew"], language: .en), "not inside another name")
        XCTAssertTrue(CustomMasterSet.matches("Mew ex", species: ["Mew"], language: .en))
        XCTAssertTrue(CustomMasterSet.matches("Mewtwo & Mew-GX", species: ["Mew"], language: .en))
        XCTAssertTrue(CustomMasterSet.matches("ピカチュウex", species: ["ピカチュウ"], language: .ja), "Japanese has no spaces")
    }

    func testFamilyAndTitle() {
        var custom = CustomMasterSet(pokemon: " eevee ")
        XCTAssertEqual(custom.species, ["Eevee"])
        XCTAssertEqual(custom.title, "Every Eevee")
        custom.includesFamily = true
        XCTAssertEqual(custom.species.count, 9)
        XCTAssertTrue(custom.species.contains("Sylveon"))
        XCTAssertEqual(custom.title, "Eevee family")

        let unknown = CustomMasterSet(pokemon: "Missingno", includesFamily: true)
        XCTAssertNil(unknown.family)
        XCTAssertEqual(unknown.species, ["Missingno"], "no family known: just the Pokémon")
        XCTAssertEqual(CustomMasterSet(pokemon: "ピカチュウ", language: .ja).title, "Every ピカチュウ (JP)")
        XCTAssertNil(CustomMasterSet(pokemon: "Pikachu", language: .ja).family, "the family table is English")
        XCTAssertEqual(CustomMasterSet(pokemon: "  ").species, [])
    }

    func testArrangeOldestSetFirstInSetOrderEachOnce() {
        let sets = [set("151", "2023-09-22"), set("Base Set", "1999-01-09"), set("Jungle", "1999-06-16")]
        let found = [
            card("a", "Pikachu", set: "151", number: "25"),
            card("b", "Pikachu", set: "Base Set", number: "58"),
            card("c", "Raichu", set: "Base Set", number: "14"),
            card("d", "Pikachu", set: "Jungle", number: "60"),
            card("e", "Surfing Pikachu", set: "Base Set", number: "11"),
            card("a", "Pikachu", set: "151", number: "25"),
            card("f", "Pikachu", set: "Jungle JP", number: "60", language: .ja)
        ]
        let arranged = CustomMasterSet(pokemon: "Pikachu").arrange(found, sets: sets)
        XCTAssertEqual(arranged.map(\.id), ["e", "b", "d", "a"], "Base Set by number, then Jungle, then 151; once each")
        XCTAssertTrue(arranged.allSatisfy { $0.variants == nil && $0.variant == nil }, "one pocket per card")
    }

    func testSetRangeKeepsOnlyThatRun() {
        let sets = [set("Base Set", "1999-01-09"), set("Jungle", "1999-06-16"), set("Fossil", "1999-10-10"), set("151", "2023-09-22")]
        let found = sets.enumerated().map { card("\($0.offset)", "Eevee", set: $0.element.name, number: "\($0.offset + 1)") }
        var custom = CustomMasterSet(pokemon: "Eevee", firstSet: sets[1], lastSet: sets[2])
        XCTAssertEqual(custom.arrange(found, sets: sets).map(\.setName), ["Jungle", "Fossil"])
        custom.firstSet = nil
        XCTAssertEqual(custom.arrange(found, sets: sets).map(\.setName), ["Base Set", "Jungle", "Fossil"], "from the first set")
        custom.firstSet = sets[2]
        custom.lastSet = sets[1]
        XCTAssertEqual(custom.arrange(found, sets: sets).map(\.setName), ["Jungle", "Fossil"], "either way round")
    }

    func testFindsEveryPageOfResultsForEachFamilyMember() async throws {
        let base = (0..<130).map { card("p\($0)", "Pikachu", set: "Set \($0 / 50)", number: "\($0)") }
        let catalog = FixtureCardCatalog(cards: base + [
            card("r1", "Raichu", set: "Set 0", number: "200"),
            card("c1", "Pichu", set: "Set 1", number: "201"),
            card("x1", "Pikachu Cosplay Trainer", set: "Set 2", number: "202")
        ])
        let family = CustomMasterSet(pokemon: "Pikachu", includesFamily: true)
        let cards = try await family.cards(from: catalog, sets: [])
        XCTAssertEqual(cards.count, 133, "130 across two pages, plus Raichu, Pichu and the trainer naming Pikachu")
        XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
    }

    @MainActor
    func testCreatesABinderWhoseProgressCountsItsPokemon() throws {
        let container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let store = BinderStore(context: container.mainContext)
        let custom = CustomMasterSet(pokemon: "Eevee", includesFamily: true)
        let cards = ["Eevee", "Vaporeon", "Jolteon", "Flareon", "Espeon", "Umbreon", "Leafeon", "Glaceon", "Sylveon", "Eevee"]
            .enumerated().map { card("\($0.offset)", $0.element, set: "Mix", number: "\($0.offset + 1)").anyPrinting }
        let binder = store.createCustomSet(custom, cards: cards, layout: .pocket9)

        XCTAssertEqual(binder.title, "Eevee family")
        XCTAssertEqual(binder.completeSetID, CustomMasterSet.binderSetID)
        XCTAssertEqual(binder.completeSetCardCount, 10)
        XCTAssertEqual(binder.orderedPages.map(\.title), ["Page 1", "Page 2"])
        XCTAssertEqual(binder.orderedPages.map { $0.grid.cards.count }, [9, 1])
        XCTAssertEqual(binder.orderedPages[0].grid.slots[1].card?.name, "Vaporeon", "in the order given")
        XCTAssertEqual(binder.customSetSpecies?.count, 9)

        XCTAssertTrue(binder.pages.allSatisfy(\.isSetPage))

        // A card added beside the set doesn't count toward it.
        let extra = store.addPage(to: binder)
        var grid = extra.grid
        grid.setCard(card("z", "Snorlax", set: "Mix", number: "99"), at: 0)
        extra.grid = grid
        var first = binder.orderedPages[0].grid
        first.markOwned(at: 0)
        binder.orderedPages[0].grid = first

        let dashboard = BinderDashboard(pages: binder.orderedPages.compactMap(\.wishlistPage), prices: [:], completeSet: binder.setScope)
        let set = try XCTUnwrap(dashboard.completeSetInfo)
        XCTAssertTrue(set.isCustom)
        XCTAssertEqual(set.name, "Eevee family")
        XCTAssertEqual(set.tally.owned, 1)
        XCTAssertEqual(set.tally.total, 10)
        XCTAssertEqual(dashboard.overall.total, 11, "the whole binder still counts Snorlax")
    }

    func testOtherMasterSetsAreNotCustom() {
        let page = WishlistPage(id: UUID(), title: "P", binderTitle: "B", grid: PageGrid(layout: .pocket4), updatedAt: .now)
        let dashboard = BinderDashboard(pages: [page], prices: [:], completeSet: .init(name: "Jungle", language: .en, tier: .standard))
        XCTAssertEqual(dashboard.completeSetInfo?.isCustom, false)
        XCTAssertEqual(PaywallView.headline(.customMasterSet), "Custom master sets are \(AppBrand.pro)")
        XCTAssertNil(PaywallView.lead(.pages))
    }
}
