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

    private func price(_ card: CardRef, _ amount: Decimal) -> (String, CardPrice) {
        (card.printingKey, CardPrice(key: card.printingKey, variant: "normal", currency: "USD", marketPrice: amount, updatedAt: .now))
    }

    func testOnlyOwnedPocketsOnePerPrintingWithEveryPlace() {
        let pikachu = card("Pikachu", number: "58")
        let holo = card("Pikachu", number: "58", variant: "holofoil")
        let entries = OwnedCollection.entries([
            page("Page 1", owned: [pikachu, card("Eevee")], wanted: [card("Mew")]),
            page("Page 3", binder: nil, owned: [pikachu, holo], age: 10),
        ])
        XCTAssertEqual(entries.map(\.card.name), ["Pikachu", "Eevee", "Pikachu"], "wanted Mew isn't owned")
        let first = entries[0]
        XCTAssertEqual(first.copies, 1, "one card shown on two pages")
        XCTAssertEqual(first.places.map(\.label), ["Pulls · Page 1", "Drafts · Page 3"])
        XCTAssertEqual(first.placeSummary, "Pulls · Page 1, Drafts · Page 3")
        XCTAssertEqual(entries[2].card.variant, "holofoil", "another printing is its own row")
        XCTAssertEqual(entries[1].placeSummary, "Pulls · Page 1")
    }

    func testTwoPocketsOnOnePageNameThePageOnce() {
        let eevee = card("Eevee")
        let entry = OwnedCollection.entries([page("Page 1", owned: [eevee, eevee])])[0]
        XCTAssertEqual(entry.placeSummary, "Pulls · Page 1")
        XCTAssertEqual(entry.places.map(\.index), [0, 1])
    }

    func testSearchSetAndLanguageFilters() {
        let entries = OwnedCollection.entries([page("P", owned: [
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
        let entries = OwnedCollection.entries([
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

    func testValueCountsEveryCopy() {
        let eevee = card("Eevee")
        let mew = card("Mew")
        let pages = [page("P", owned: [eevee, eevee, mew])]
        let prices = Dictionary(uniqueKeysWithValues: [price(eevee, 2.5)])
        let once = OwnedCollection.value(OwnedCollection.entries(pages), prices: prices)
        XCTAssertEqual(once.amount, 2.5, "one card in two pockets is worth one card")
        XCTAssertEqual(once.priced, 1)

        let records = [eevee.printingKey: CopiesRecord(quantity: 2, condition: nil)]
        let twice = OwnedCollection.value(OwnedCollection.entries(pages, records: records), prices: prices)
        XCTAssertEqual(twice.amount, 5, "two copies you recorded count twice")
        XCTAssertEqual(twice.priced, 2)
    }
}
