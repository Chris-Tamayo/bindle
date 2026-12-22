import XCTest
@testable import Bindle

final class PageGalleryTests: XCTestCase {
    private func card(_ name: String, set: String = "Base", language: CardLanguage = .en) -> CardRef {
        CardRef(id: "\(name)-\(set)-\(language.rawValue)", name: name, setName: set, number: "1", language: language)
    }

    private func item(
        _ title: String, binder: String?, binderOrder: Int = 0, pageOrder: Int = 0,
        owned: [CardRef] = [], wanted: [CardRef] = [], age: TimeInterval = 0
    ) -> PageGallery.Item {
        var grid = PageGrid(layout: .pocket9)
        for (index, card) in owned.enumerated() { grid.setCard(card, at: index, state: .owned) }
        for (offset, card) in wanted.enumerated() { grid.setCard(card, at: owned.count + offset, state: .wanted) }
        return PageGallery.Item(
            id: UUID(), title: title, binderTitle: binder, binderOrder: binderOrder, pageOrder: pageOrder,
            grid: grid, updatedAt: Date(timeIntervalSince1970: 1_000_000 - age)
        )
    }

    func testDraftLabelAndPlace() {
        XCTAssertEqual(item("Loose", binder: nil).placeLabel, "Draft")
        XCTAssertEqual(item("P1", binder: "Eevee").placeLabel, "Eevee")
    }

    func testSearchMatchesCardNamesAndTitles() {
        let items = [
            item("Fire", binder: "A", wanted: [card("Charizard")]),
            item("Water", binder: "A", wanted: [card("Blastoise")]),
            item("Charizard dreams", binder: nil),
        ]
        let found = PageGallery.apply(items, filter: .init(text: "chari"), sort: .recent).map(\.title)
        XCTAssertEqual(Set(found), ["Fire", "Charizard dreams"])
    }

    func testLanguageAndSetFilters() {
        let items = [
            item("JP", binder: "A", owned: [card("Eevee", set: "Prismatic", language: .ja)]),
            item("EN", binder: "A", owned: [card("Eevee", set: "Jungle")]),
        ]
        XCTAssertEqual(PageGallery.apply(items, filter: .init(language: .ja), sort: .recent).map(\.title), ["JP"])
        XCTAssertEqual(PageGallery.apply(items, filter: .init(setName: "Jungle"), sort: .recent).map(\.title), ["EN"])
        XCTAssertEqual(PageGallery.setNames(items), ["Jungle", "Prismatic"])
    }

    func testMixedPageShowsUnderBothLanguages() {
        let items = [
            item("Mixed", binder: "A", owned: [card("Eevee")], wanted: [card("Eevee", language: .ja)]),
            item("EN", binder: "A", owned: [card("Eevee")], age: 1),
            item("JP", binder: "A", owned: [card("Eevee", language: .ja)], age: 2),
        ]
        func titles(_ language: CardLanguage?) -> [String] {
            PageGallery.apply(items, filter: .init(language: language), sort: .recent).map(\.title)
        }
        XCTAssertEqual(titles(.en), ["Mixed", "EN"])
        XCTAssertEqual(titles(.ja), ["Mixed", "JP"])
        XCTAssertEqual(titles(nil), ["Mixed", "EN", "JP"])
        XCTAssertEqual(items.map(\.mixedLanguageLabel), ["EN + JP", nil, nil])
    }

    func testSorts() {
        let items = [
            item("B2", binder: "B", binderOrder: 1, pageOrder: 1, owned: [card("a")], age: 30),
            item("Draft", binder: nil, age: 10),
            item("A1", binder: "A", binderOrder: 0, pageOrder: 0, owned: [card("a"), card("b")], age: 20),
            item("B1", binder: "B", binderOrder: 1, pageOrder: 0, age: 0),
        ]
        XCTAssertEqual(PageGallery.sorted(items, by: .recent).map(\.title), ["B1", "Draft", "A1", "B2"])
        XCTAssertEqual(PageGallery.sorted(items, by: .binder).map(\.title), ["Draft", "A1", "B1", "B2"])
        XCTAssertEqual(PageGallery.sorted(items, by: .complete).first?.title, "A1")
    }
}
