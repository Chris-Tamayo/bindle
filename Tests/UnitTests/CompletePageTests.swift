import XCTest
@testable import Bindle

/// PRD v1.4 J: "Complete this page" picks cards that fit the page's theme.
final class CompletePageTests: XCTestCase {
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
        let themes = CompletePage.themes(on: eeveePage)
        let missing = ["Flareon", "Espeon", "Umbreon", "Leafeon", "Glaceon", "Sylveon"]
        XCTAssertEqual(themes.first, .family(name: "Eevee", missing: missing), "3 cards share the family and the set; family wins")
        XCTAssertEqual(themes[1], .set("Jungle"))
        XCTAssertEqual(Set(themes.dropFirst(2)), [.pokemon("Eevee"), .pokemon("Vaporeon"), .pokemon("Jolteon")])

        let setPage = [card("a", "Charizard", set: "Base Set"), card("b", "Mewtwo", set: "Base Set"), card("c", "Snorlax")]
        XCTAssertEqual(CompletePage.themes(on: setPage).first, .set("Base Set"), "a page built on one set suggests that set")
    }

    func testAFullFamilyIsNoLongerATheme() {
        let line = [card("1", "Charmander"), card("2", "Charmeleon"), card("3", "Charizard ex", set: "151")]
        let themes = CompletePage.themes(on: line)
        XCTAssertFalse(themes.contains { if case .family = $0 { true } else { false } }, "nothing left to add from the family")
        XCTAssertEqual(themes.first, .set("Jungle"))
    }

    func testEeveelutionsAreSuggestedFirstOneOfEachWithTheirReason() {
        let themes = CompletePage.themes(on: eeveePage)
        let family = themes[0]
        let results: [CompletePage.Theme: [CardRef]] = [
            family: [card("f1", "Flareon"), card("f2", "Flareon", set: "Base Set"), card("u1", "Umbreon V", set: "Evolving Skies"),
                     card("s1", "Sylveon V", set: "Evolving Skies"), card("es", "Espeon", set: "Neo Discovery"),
                     card("vx", "Vaporeon", set: "Base Set"), card("jp", "Flareon", set: "151", language: .ja)],
            .set("Jungle"): [card("e", "Eevee"), card("sn", "Snorlax"), card("f1", "Flareon"), card("other", "Pikachu", set: "Base Set")],
        ]
        let picked = CompletePage.suggestions(themes: themes, results: results, excluding: Set(eeveePage.map(\.id)), language: .en)
        XCTAssertEqual(picked.map(\.id), ["f1", "es", "u1", "s1", "f2", "sn"],
                       "one of each missing Eeveelution, then a second Flareon, then the set; no Vaporeon, no Japanese card")
        XCTAssertEqual(picked.first?.reason, "Same family · Eevee")
        XCTAssertEqual(picked.last?.reason, "Same set · Jungle")
    }

    func testNothingOnThePageOrAlreadyPickedIsSuggested() {
        let themes = [CompletePage.Theme.pokemon("Pikachu")]
        let results: [CompletePage.Theme: [CardRef]] = [
            .pokemon("Pikachu"): [card("p1", "Pikachu"), card("p2", "Pikachu"), card("p2", "Pikachu"), card("r", "Raichu")],
        ]
        let picked = CompletePage.suggestions(themes: themes, results: results, excluding: ["p1"], language: .en)
        XCTAssertEqual(picked.map(\.id), ["p2"], "not on the page, no repeats, only the same Pokémon")
        XCTAssertEqual(picked.first?.reason, "Same Pokémon · Pikachu")
    }

    func testSuggestionsWaitForTwoCardsAndAnEmptyPocket() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("e", "Eevee"), at: 0)
        XCTAssertFalse(CompletePage.shouldSuggest(for: grid), "one card is not enough to go on")
        grid.setCard(card("v", "Vaporeon"), at: 1)
        XCTAssertTrue(CompletePage.shouldSuggest(for: grid))
        grid.setCard(card("j", "Jolteon"), at: 2)
        grid.setCard(card("f", "Flareon"), at: 3)
        XCTAssertFalse(CompletePage.shouldSuggest(for: grid), "a full page has nowhere to put a suggestion")
    }

    func testThePageLanguageIsWhatMostCardsAreIn() {
        XCTAssertEqual(CompletePage.language(of: eeveePage + [card("x", "イーブイ", language: .ja)]), .en)
        XCTAssertEqual(CompletePage.language(of: [card("x", "イーブイ", language: .ja)]), .ja)
        XCTAssertNil(CompletePage.language(of: []))
    }
}
