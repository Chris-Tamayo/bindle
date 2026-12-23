import XCTest
@testable import Bindle

final class OwnedCollectionTests: XCTestCase {
    private func card(
        _ name: String, set: String = "Base", number: String = "1", language: CardLanguage = .en, variant: String? = nil
    ) -> CardRef {
        var card = CardRef(id: "\(name)-\(set)-\(number)", name: name, setName: set, number: number, language: language)
        card.variant = variant
        return card
    }

    private func page(
        _ title: String, binder: String? = "Pulls", owned: [CardRef] = [], wanted: [CardRef] = [], age: TimeInterval = 0
    ) -> OwnedCollection.PageInput {
        var grid = PageGrid(layout: .pocket9)
        for (index, card) in owned.enumerated() { grid.setCard(card, at: index, state: .owned) }
        for (offset, card) in wanted.enumerated() { grid.setCard(card, at: owned.count + offset, state: .wanted) }
        return .init(id: UUID(), title: title, binderTitle: binder, grid: grid,
                     updatedAt: Date(timeIntervalSince1970: 1_000_000 - age))
    }

    /// The entries for a list that holds every card marked owned on the pages.
    private func entries(_ pages: [OwnedCollection.PageInput]) -> [OwnedCollection.Entry] {
        var seen = Set<String>()
        let cards = pages.flatMap(\.grid.slots).compactMap { $0.state == .owned ? $0.card : nil }
        return OwnedCollection.entries(cards.filter { seen.insert($0.printingKey).inserted }.map { .init(card: $0) }, pages: pages)
    }

    private func price(_ card: CardRef, _ amount: Decimal) -> (String, CardPrice) {
        (card.printingKey, CardPrice(key: card.printingKey, variant: "normal", currency: "USD", marketPrice: amount, updatedAt: .now))
    }

    func testOnlyOwnedPocketsOnePerPrintingWithEveryPlace() {
        let pikachu = card("Pikachu", number: "58")
        let raichu = card("Raichu", variant: "holofoil")
        let entries = self.entries([
            page("Page 1", owned: [pikachu, card("Eevee")], wanted: [card("Mew")]),
            page("Page 3", binder: nil, owned: [pikachu, raichu], age: 10),
        ])
        XCTAssertEqual(entries.map(\.card.name), ["Pikachu", "Eevee", "Raichu"], "wanted Mew isn't owned")
        let first = entries[0]
        XCTAssertEqual(first.places.map(\.label), ["Pulls · Page 1", "Drafts · Page 3"])
        XCTAssertEqual(first.placeSummary, "Pulls · Page 1, Drafts · Page 3")
        XCTAssertEqual(entries[2].card.variant, "holofoil", "a named printing keeps its name")
        XCTAssertEqual(entries[1].placeSummary, "Pulls · Page 1")
    }

    func testTwoPocketsOnOnePageNameThePageOnce() {
        let eevee = card("Eevee")
        let entry = entries([page("Page 1", owned: [eevee, eevee])])[0]
        XCTAssertEqual(entry.placeSummary, "Pulls · Page 1")
        XCTAssertEqual(entry.places.map(\.index), [0, 1])
    }

    func testSearchSetAndLanguageFilters() {
        let entries = self.entries([page("P", owned: [
            card("Charizard", set: "Base", number: "4"),
            card("Eevee", set: "Jungle", number: "51"),
            card("Eevee", set: "Prismatic", number: "74", language: .ja),
        ])])
        func names(_ filter: OwnedCollection.Filter) -> [String] {
            OwnedCollection.apply(entries, filter: filter, sort: .set, prices: [:]).map { "\($0.card.name) \($0.card.setName)" }
        }
        XCTAssertEqual(names(.init(text: "char")), ["Charizard Base"])
        XCTAssertEqual(names(.init(text: "jung")), ["Eevee Jungle"], "matches the set name too")
        XCTAssertEqual(names(.init(text: "51")), ["Eevee Jungle"], "and the number")
        XCTAssertEqual(names(.init(language: .ja)), ["Eevee Prismatic"])
        XCTAssertEqual(names(.init(setName: "Jungle")), ["Eevee Jungle"])
        XCTAssertFalse(OwnedCollection.Filter(text: "  ").isActive)
        XCTAssertEqual(OwnedCollection.setNames(entries), ["Base", "Jungle", "Prismatic"])
    }

    func testSorts() {
        let base10 = card("Mewtwo", number: "10")
        let base2 = card("Blastoise", number: "2")
        let jungle = card("Abra", set: "Jungle", number: "1")
        let entries = self.entries([
            page("Old", owned: [base10], age: 100),
            page("New", owned: [jungle, base2]),
        ])
        func order(_ sort: OwnedCollection.Sort, _ prices: [String: CardPrice] = [:]) -> [String] {
            OwnedCollection.sorted(entries, by: sort, prices: prices).map(\.card.name)
        }
        XCTAssertEqual(order(.set), ["Blastoise", "Mewtwo", "Abra"], "set, then number as a number (2 before 10)")
        XCTAssertEqual(order(.name), ["Abra", "Blastoise", "Mewtwo"])
        XCTAssertEqual(order(.recent), ["Abra", "Blastoise", "Mewtwo"], "newest page first")
        let prices = Dictionary(uniqueKeysWithValues: [price(base10, 5), price(jungle, 40)])
        XCTAssertEqual(order(.price, prices), ["Abra", "Mewtwo", "Blastoise"], "unpriced last")
    }

    func testValueCountsEachCardOnce() {
        let eevee = card("Eevee")
        let mew = card("Mew")
        let entries = self.entries([page("P", owned: [eevee, eevee, mew]), page("Q", owned: [eevee])])
        let value = OwnedCollection.value(entries, prices: Dictionary(uniqueKeysWithValues: [price(eevee, 2.5)]))
        XCTAssertEqual(value.amount, 2.5, "one card in three pockets is worth one card")
        XCTAssertEqual(value.priced, 1)
    }

    func testAnOwnedCardOnNoPageStaysAndTwoPrintingsAreTwoCards() {
        let holo = card("Pikachu", variant: "holofoil"), reverse = card("Pikachu", variant: "reverse")
        let entries = OwnedCollection.entries([.init(card: holo, condition: .nearMint), .init(card: reverse)], pages: [])
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].placeSummary, "Not on a page")
        XCTAssertEqual(entries[0].condition, .nearMint)
    }

    func testACardOwnedInANamedPrintingAndInNoneIsOneCard() {
        let plain = card("Pikachu"), holo = card("Pikachu", variant: "holofoil")
        let entries = self.entries([page("Theme", owned: [plain]), page("Set", owned: [holo], age: 10)])
        XCTAssertEqual(entries.map(\.card.printingKey), [holo.printingKey])
        XCTAssertEqual(entries[0].placeSummary, "Pulls · Theme, Pulls · Set")
    }
}
