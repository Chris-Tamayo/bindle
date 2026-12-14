import XCTest
@testable import Bindle

/// PRD v1.4 K2: arranging a binder only moves cards, in the chosen order.
final class BinderArrangementTests: XCTestCase {
    private func card(_ id: String, _ name: String, set: String = "Jungle", number: String, rarity: String? = nil) -> CardRef {
        var ref = CardRef(id: id, name: name, setName: set, number: number, language: .en)
        ref.rarity = rarity
        return ref
    }

    private func grid(_ layout: PageLayout, _ cards: [(CardRef, SlotState)?]) -> PageGrid {
        PageGrid(layout: layout, slots: cards.map { $0.map { Slot(card: $0.0, state: $0.1) } ?? .empty })
    }

    private let snorlax = (CardRef(id: "base2-11", name: "Snorlax", setName: "Jungle", number: "11", language: .en), SlotState.owned)
    private var binder: [PageGrid] {
        [
            grid(.pocket4, [snorlax, nil, (card("base1-4", "Charizard", set: "Base Set", number: "4", rarity: "Rare Holo"), .wanted),
                            (card("base2-3", "Flareon", number: "3", rarity: "Rare Holo"), .owned)]),
            grid(.pocket4, [(card("base1-58", "Pikachu", set: "Base Set", number: "58", rarity: "Common"), .owned), nil,
                            (card("base2-51", "Eevee", number: "51", rarity: "Common"), .wanted), nil]),
        ]
    }

    private func names(_ grids: [PageGrid]?) -> [[String]] {
        (grids ?? []).map { $0.slots.map { $0.card?.name ?? "-" } }
    }

    func testSetOrderKeepsSetsInTheOrderTheBinderShowsThemThenNumbers() {
        let arranged = BinderArrangement.arrange(binder, by: .set)
        XCTAssertEqual(names(arranged), [["Flareon", "Snorlax", "Eevee", "Charizard"], ["Pikachu", "-", "-", "-"]],
                       "Jungle first (it's on page 1 first), 3 before 11 before 51; empty pockets go to the end")
    }

    func testNameRarityAndValueOrders() {
        XCTAssertEqual(Array(names(BinderArrangement.arrange(binder, by: .name)).joined()),
                       ["Charizard", "Eevee", "Flareon", "Pikachu", "Snorlax", "-", "-", "-"])
        XCTAssertEqual(Array(names(BinderArrangement.arrange(binder, by: .rarity)).joined()),
                       ["Flareon", "Charizard", "Eevee", "Pikachu", "Snorlax", "-", "-", "-"],
                       "holos first, in set order; unknown rarity last")
        let prices: [String: Decimal] = ["Pikachu": 2, "Charizard": 300, "Eevee": 5]
        XCTAssertEqual(Array(names(BinderArrangement.arrange(binder, by: .value) { prices[$0.name] }).joined()),
                       ["Charizard", "Eevee", "Pikachu", "Flareon", "Snorlax", "-", "-", "-"],
                       "highest price first; unpriced last, in set order")
    }

    func testArrangingOnlyMovesCards() throws {
        for order in BinderArrangement.Order.allCases {
            let arranged = try XCTUnwrap(BinderArrangement.arrange(binder, by: order))
            XCTAssertEqual(arranged.map(\.layout), binder.map(\.layout), "\(order): every page keeps its pockets, no page added")
            let before = BinderArrangement.filledSlots(of: binder)
            let after = BinderArrangement.filledSlots(of: arranged)
            XCTAssertEqual(Set(before), Set(after), "\(order): same cards with the same owned or wanted state")
            XCTAssertEqual(before.count, after.count)
        }
        let arranged = try XCTUnwrap(BinderArrangement.arrange(binder, by: .name))
        let snorlaxSlot = BinderArrangement.filledSlots(of: arranged).first { $0.card?.name == "Snorlax" }
        XCTAssertEqual(snorlaxSlot?.state, .owned, "owned stays owned")
    }

    func testArrangingTwiceChangesNothingTheSecondTime() throws {
        let once = try XCTUnwrap(BinderArrangement.arrange(binder, by: .set))
        XCTAssertEqual(BinderArrangement.movedCount(from: binder, to: once), 4, "Pikachu is already first on page 2")
        let twice = try XCTUnwrap(BinderArrangement.arrange(once, by: .set))
        XCTAssertEqual(twice, once)
        XCTAssertEqual(BinderArrangement.movedCount(from: once, to: twice), 0)
    }

    func testCardsThatNeedMorePagesAreNotPlaced() {
        let slots = (1...5).map { Slot(card: card("c\($0)", "Card \($0)", number: "\($0)"), state: .wanted) }
        XCTAssertNil(BinderArrangement.place(slots, into: [.pocket4]), "5 cards don't fit 4 pockets: stop, never drop one")
        XCTAssertEqual(BinderArrangement.place(slots, into: [.pocket4, .pocket4])?.map(\.cards.count), [4, 1])
    }

    func testMasterSetsStartInSetOrder() {
        XCTAssertEqual(BinderArrangement.defaultOrder(isMasterSet: true, lastUsed: .value), .set)
        XCTAssertEqual(BinderArrangement.defaultOrder(isMasterSet: false, lastUsed: .value), .value)
        XCTAssertEqual(BinderArrangement.defaultOrder(isMasterSet: false, lastUsed: nil), .set)
    }

    func testRarityRanks() {
        XCTAssertGreaterThan(BinderArrangement.rarityRank("Special Illustration Rare"), BinderArrangement.rarityRank("Double Rare"))
        XCTAssertGreaterThan(BinderArrangement.rarityRank("RR"), BinderArrangement.rarityRank("C"))
        XCTAssertEqual(BinderArrangement.rarityRank(nil), 0)
    }
}
