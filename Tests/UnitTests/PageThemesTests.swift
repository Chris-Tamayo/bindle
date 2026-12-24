import XCTest
@testable import Bindle

/// PRD v1.4 J: "Recommended for this page" picks cards that fit the page's theme.
final class PageThemesTests: XCTestCase {
    private func card(_ id: String, _ name: String, set: String = "Jungle", language: CardLanguage = .en) -> CardRef {
        CardRef(id: id, name: name, setName: set, number: id, language: language)
    }

    private var eeveePage: [CardRef] {
        [card("e", "Eevee"), card("v", "Vaporeon"), card("j", "Jolteon")]
    }

    func testFamiliesKnowTheEvolutionLines() {
        XCTAssertEqual(PokemonFamilies.family(of: "Charmeleon"), ["Charmander", "Charmeleon", "Charizard"])
        XCTAssertEqual(PokemonFamilies.family(of: "Sylveon")?.first, "Eevee")
        XCTAssertNil(PokemonFamilies.family(of: "Mewtwo"), "a Pokémon with no line has no family theme")
    }

    func testThePageThemeMostCardsShareComesFirstAndFamilyWinsATie() {
        let themes = PageThemes.themes(on: eeveePage)
        let missing = ["Flareon", "Espeon", "Umbreon", "Leafeon", "Glaceon", "Sylveon"]
        XCTAssertEqual(themes.first, .family(name: "Eevee", missing: missing), "3 cards share the family and the set; family wins")
        XCTAssertEqual(themes[1], .set("Jungle"))
        XCTAssertEqual(Set(themes.dropFirst(2)), [.pokemon("Eevee"), .pokemon("Vaporeon"), .pokemon("Jolteon")])

        let setPage = [card("a", "Charizard", set: "Base Set"), card("b", "Mewtwo", set: "Base Set"), card("c", "Snorlax")]
        XCTAssertEqual(PageThemes.themes(on: setPage).first, .set("Base Set"), "a page built on one set suggests that set")
    }

    func testAFullFamilyIsNoLongerATheme() {
        let line = [card("1", "Charmander"), card("2", "Charmeleon"), card("3", "Charizard ex", set: "151")]
        let themes = PageThemes.themes(on: line)
        XCTAssertFalse(themes.contains { if case .family = $0 { true } else { false } }, "nothing left to add from the family")
        XCTAssertEqual(themes.first, .set("Jungle"))
    }

    func testEeveelutionsAreSuggestedFirstOneOfEachWithTheirReason() {
        let themes = PageThemes.themes(on: eeveePage)
        let family = themes[0]
        let results: [PageThemes.Theme: [CardRef]] = [
            family: [card("f1", "Flareon"), card("f2", "Flareon", set: "Base Set"), card("u1", "Umbreon V", set: "Evolving Skies"),
                     card("s1", "Sylveon V", set: "Evolving Skies"), card("es", "Espeon", set: "Neo Discovery"),
                     card("vx", "Vaporeon", set: "Base Set"), card("jp", "Flareon", set: "151", language: .ja)],
            .set("Jungle"): [card("e", "Eevee"), card("sn", "Snorlax"), card("f1", "Flareon"), card("other", "Pikachu", set: "Base Set")],
        ]
        let picked = PageThemes.suggestions(themes: themes, results: results, excluding: Set(eeveePage.map(\.id)), language: .en)
        XCTAssertEqual(picked.map(\.id), ["f1", "es", "u1", "s1", "sn", "f2"],
                       "one of each missing Eeveelution, then the set, then a second Flareon; no Vaporeon, no Japanese card")
        XCTAssertEqual(picked.first?.reason, "Same family · Eevee")
        XCTAssertEqual(picked[4].reason, "Same set · Jungle")
    }

    func testNothingOnThePageOrAlreadyPickedIsSuggested() {
        let themes = [PageThemes.Theme.pokemon("Pikachu")]
        let results: [PageThemes.Theme: [CardRef]] = [
            .pokemon("Pikachu"): [card("p1", "Pikachu"), card("p2", "Pikachu"), card("p2", "Pikachu"), card("r", "Raichu")],
        ]
        let picked = PageThemes.suggestions(themes: themes, results: results, excluding: ["p1"], language: .en)
        XCTAssertEqual(picked.map(\.id), ["p2"], "not on the page, no repeats, only the same Pokémon")
        XCTAssertEqual(picked.first?.reason, "Same Pokémon · Pikachu")
    }

    func testAPokemonWithManyPrintingsLeavesRoomForTheSet() {
        let page = [card("p0", "Pikachu", set: "Base Set")]
        let themes = PageThemes.themes(on: page)
        func ids(pikachu: Int, set: Int) -> [String] {
            let results: [PageThemes.Theme: [CardRef]] = [
                .family(name: "Pichu", missing: ["Pichu", "Raichu"]): [card("r1", "Raichu"), card("r2", "Raichu"), card("c1", "Pichu")],
                .pokemon("Pikachu"): (0..<pikachu).map { card("p\($0)", "Pikachu") },
                .set("Base Set"): (0..<set).map { card("s\($0)", "Card \($0)", set: "Base Set") },
            ]
            return PageThemes.suggestions(themes: themes, results: results, excluding: ["p0"], language: .en).map(\.id)
        }
        XCTAssertEqual(ids(pikachu: 20, set: 20), ["c1", "r1", "p1", "p2", "s0", "s1"], "evolutions, the same Pokémon, then the set")
        XCTAssertEqual(ids(pikachu: 20, set: 0), ["c1", "r1", "p1", "p2", "r2", "p3"], "unused places go back")
    }

    func testThePageLanguageIsWhatMostCardsAreIn() {
        XCTAssertEqual(PageThemes.language(of: eeveePage + [card("x", "イーブイ", language: .ja)]), .en)
        XCTAssertEqual(PageThemes.language(of: [card("x", "イーブイ", language: .ja)]), .ja)
        XCTAssertNil(PageThemes.language(of: []))
    }
}
