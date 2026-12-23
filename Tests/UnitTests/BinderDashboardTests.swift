import XCTest
@testable import Bindle

final class BinderDashboardTests: XCTestCase {
    private func card(_ id: String, set: String = "Neo Revelation", language: CardLanguage = .en) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: set, number: id, language: language)
    }

    private func price(_ key: String, _ amount: Decimal) -> CardPrice {
        CardPrice(key: key, variant: "normal", currency: "USD", marketPrice: amount, updatedAt: .now)
    }

    private func page(_ slots: [(CardRef, SlotState)], title: String = "P") -> WishlistPage {
        var grid = PageGrid(layout: .pocket9)
        for (index, slot) in slots.enumerated() { grid.setCard(slot.0, at: index, state: slot.1) }
        return WishlistPage(id: UUID(), title: title, binderTitle: "B", grid: grid, updatedAt: .now)
    }

    func testOverallProgressValueAndMissingAcrossPages() {
        let pages = [
            page([(card("a"), .owned), (card("b"), .wanted)]),
            page([(card("c"), .wanted), (card("d"), .owned)]),
        ]
        let prices = ["a": price("a", 10), "b": price("b", 4)]
        let dashboard = BinderDashboard(pages: pages, prices: prices)
        XCTAssertEqual(dashboard.overall.label, "2 of 4 · 50%")
        XCTAssertEqual(dashboard.overall.value.ownedValue, 10)
        XCTAssertEqual(dashboard.overall.costLabel, "$4.00 to complete")
        XCTAssertEqual(dashboard.overall.value.coverageNote, "Based on 1 of 2 missing cards")
        XCTAssertEqual(dashboard.missing.map(\.card.id), ["b", "c"])
        XCTAssertNil(dashboard.completeSetInfo)
    }

    func testACardOnTwoPagesIsWorthOneButFillsBothPockets() {
        let pages = [
            page([(card("a"), .owned), (card("b"), .wanted)]),
            page([(card("a"), .owned), (card("b"), .wanted)]),
        ]
        let overall = BinderDashboard(pages: pages, prices: ["a": price("a", 10), "b": price("b", 4)]).overall
        XCTAssertEqual(overall.label, "2 of 4 · 50%")
        XCTAssertEqual(overall.value.ownedValue, 10)
        XCTAssertEqual(overall.costLabel, "$4.00 to complete")
    }

    func testCompleteSetCountsOnlyItsOwnCards() {
        let pages = [
            page([(card("1", set: "Jungle"), .owned), (card("2", set: "Jungle"), .wanted)]),
            page([(card("x"), .wanted), (card("3", set: "Jungle", language: .ja), .wanted)]),
        ]
        let dashboard = BinderDashboard(pages: pages, prices: [:], completeSet: .init(name: "Jungle", language: .en, tier: .standard))
        XCTAssertEqual(dashboard.completeSetInfo?.tally.label, "1 of 2 · 50%")
        XCTAssertEqual(dashboard.completeSetInfo?.tally.costLabel, "No price data", "never $0")
        XCTAssertEqual(dashboard.completeSetInfo?.tier, .standard)
        XCTAssertEqual(dashboard.overall.total, 4)
    }

    func testOlderCompleteSetWithoutNameUsesWholeBinder() {
        let pages = [page([(card("1"), .owned), (card("2"), .owned)])]
        let dashboard = BinderDashboard(pages: pages, prices: [:], completeSet: .init(name: nil, language: .en, tier: .standard))
        XCTAssertEqual(dashboard.completeSetInfo?.tally.label, "2 of 2 · 100%")
        XCTAssertEqual(dashboard.completeSetInfo?.tally.costLabel, "Complete")
    }

    func testHeadlineIsTheMasterSetWhenOtherCardsShareTheBinder() {
        let pages = [
            page([(card("x"), .owned), (card("y"), .wanted)], title: "Before"),
            page([(card("1", set: "Jungle"), .owned), (card("2", set: "Jungle"), .wanted), (card("3", set: "Jungle"), .wanted)]),
        ]
        let dashboard = BinderDashboard(pages: pages, prices: [:], completeSet: .init(name: "Jungle", language: .en, tier: .standard))
        XCTAssertEqual(dashboard.headline.label, "1 of 3 · 33%")
        XCTAssertEqual(dashboard.wholeBinderNote, "Whole binder: 2 of 5 · 40%")

        let plain = BinderDashboard(pages: pages, prices: [:])
        XCTAssertEqual(plain.headline.label, "2 of 5 · 40%")
        XCTAssertNil(plain.wholeBinderNote)
    }
}
