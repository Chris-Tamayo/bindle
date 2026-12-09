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
}
