import XCTest
@testable import Bindle

final class RecommendationsTests: XCTestCase {
    private func card(_ id: String, _ name: String, set: String = "Jungle") -> CardRef {
        CardRef(id: id, name: name, setName: set, number: id, language: .en)
    }

    func testPokemonNameDropsPrintingSuffixes() {
        XCTAssertEqual(Recommendations.pokemonName(of: card("1", "Charizard ex")), "Charizard")
        XCTAssertEqual(Recommendations.pokemonName(of: card("2", "Umbreon VMAX")), "Umbreon")
        XCTAssertEqual(Recommendations.pokemonName(of: card("3", "Entei V")), "Entei")
        XCTAssertEqual(Recommendations.pokemonName(of: card("4", "Eevee")), "Eevee")
        // Spellings from the live catalog.
        let spellings = [
            "M Charizard EX", "Charizard-GX", "Charizard ☆ δ",
            "Charizard GX (SM Black Star Promo)", "Charizard Star (Delta Species)",
        ]
        for name in spellings {
            XCTAssertEqual(Recommendations.pokemonName(of: card("5", name)), "Charizard", name)
        }
        XCTAssertEqual(Recommendations.pokemonName(of: card("6", "Mewtwo & Mew GX")), "Mewtwo & Mew")
    }

    func testSeedsPreferTheLatestPicksThenThePage() {
        let seeds = Recommendations.seeds(
            selected: [card("a", "Eevee"), card("b", "Vaporeon")],
            onPage: [card("c", "Jolteon")]
        )
        XCTAssertEqual(seeds.map(\.id), ["b", "a"])
        XCTAssertEqual(Recommendations.seeds(selected: [], onPage: [card("c", "Jolteon")]).map(\.id), ["c"])
        XCTAssertTrue(Recommendations.seeds(selected: [], onPage: []).isEmpty, "nothing to go on: no suggestions")
    }

    func testRankKeepsOrderSkipsPickedAndRepeatsAndCapsAtSix() {
        let sameName = ["e1", "e2", "picked"].map { Recommendations.Suggestion(card: card($0, "Eevee"), reason: "Same Pokémon · Eevee") }
        let sameSet = (1...8).map { Recommendations.Suggestion(card: card("s\($0)", "Card"), reason: "Same set · Jungle") }
        let ranked = Recommendations.rank([sameName, sameName, sameSet], excluding: ["picked"])
        XCTAssertEqual(ranked.map(\.id), ["e1", "e2", "s1", "s2", "s3", "s4"])
        XCTAssertEqual(ranked.first?.reason, "Same Pokémon · Eevee")
    }

    func testMixKeepsAThirdForTheSetAndGivesBackUnusedPlaces() {
        func list(_ prefix: String, _ count: Int) -> [Recommendations.Suggestion] {
            (0..<count).map { Recommendations.Suggestion(card: card("\(prefix)\($0)", "Card"), reason: prefix) }
        }
        func mixed(_ pokemon: Int, _ set: Int) -> [String] {
            Recommendations.mix(samePokemon: list("p", pokemon), sameSet: list("s", set), excluding: ["p0"], limit: 6).map(\.id)
        }
        XCTAssertEqual(mixed(20, 20), ["p1", "p2", "p3", "p4", "s0", "s1"])
        XCTAssertEqual(mixed(20, 1), ["p1", "p2", "p3", "p4", "p5", "s0"])
        XCTAssertEqual(mixed(2, 20), ["p1", "s0", "s1", "s2", "s3", "s4"])
        XCTAssertEqual(mixed(0, 0), [])
    }

    func testSameSetMeansThatSetWithTheSameRarityFirst() async {
        func card(_ id: String, _ name: String, _ set: String, _ rarity: String) -> CardRef {
            CardRef(id: id, name: name, setName: set, number: id, language: .en, rarity: rarity)
        }
        let seed = card("4", "Charizard", "Base Set", "Rare Holo")
        let catalog = FixtureCardCatalog(cards: [
            card("1", "Abra", "Base Set", "Common"), card("2", "Alakazam", "Base Set", "Rare Holo"), seed,
            card("5", "Oddish", "Expedition Base Set", "Rare Holo"),
        ])
        let found = await Recommendations.load(selected: [seed], onPage: [], excluding: ["4"], catalog: catalog)
        XCTAssertEqual(found.map(\.id), ["2", "1"], "not Expedition Base Set, which a text search also finds")
        XCTAssertEqual(found.first?.reason, "Same set · Base Set")
    }
}
