import Foundation

/// Auto-arrange (PRD v1.4 K2): re-orders the cards across a binder's pages by
/// one order, packing them from the first pocket of the first page. It only
/// moves cards: each card keeps its owned or wanted state, nothing is added
/// or removed, every page keeps its pocket count, and no page is added.
enum BinderArrangement {
    enum Order: String, CaseIterable, Identifiable, Sendable {
        /// Sets in the order the binder first shows them, numbers in order
        /// within each set: how a master set is laid out.
        case set
        case name
        /// Rarest first.
        case rarity
        /// Highest market price first; unpriced cards last.
        case value

        var id: String { rawValue }

        var title: String {
            switch self {
            case .set: "Set"
            case .name: "Name"
            case .rarity: "Rarity"
            case .value: "Value"
            }
        }

        var explanation: String {
            switch self {
            case .set: "By set, then card number, like a master set."
            case .name: "A to Z by card name."
            case .rarity: "Rarest cards first."
            case .value: "Most valuable first. Cards without a price go last."
            }
        }
    }

    /// Where the last order used is kept (cleared for UI tests).
    static let lastOrderKey = "binder.arrangeOrder"

    /// The order the sheet starts on: master sets keep set order; other
    /// binders start on the last order used, or set order.
    static func defaultOrder(isMasterSet: Bool, lastUsed: Order?) -> Order {
        isMasterSet ? .set : lastUsed ?? .set
    }

    /// Every filled pocket, page by page in reading order.
    static func filledSlots(of grids: [PageGrid]) -> [Slot] {
        grids.flatMap { $0.slots.filter { !$0.isEmpty } }
    }

    /// Sorts filled pockets. Ties keep their current order, so arranging twice
    /// changes nothing the second time.
    static func sorted(_ slots: [Slot], by order: Order, price: (CardRef) -> Decimal? = { _ in nil }) -> [Slot] {
        let cards = slots.compactMap(\.card)
        var setRank: [String: Int] = [:]
        for card in cards where setRank[card.setName] == nil { setRank[card.setName] = setRank.count }
        func setCompare(_ lhs: CardRef, _ rhs: CardRef) -> ComparisonResult {
            let left = setRank[lhs.setName] ?? 0, right = setRank[rhs.setName] ?? 0
            if left != right { return left < right ? .orderedAscending : .orderedDescending }
            return lhs.number.localizedStandardCompare(rhs.number)
        }
        let indexed = Array(slots.enumerated())
        let result = indexed.sorted { lhs, rhs in
            guard let left = lhs.element.card, let right = rhs.element.card else { return lhs.offset < rhs.offset }
            let outcome = compare(left, right, by: order, price: price, setCompare: setCompare)
            return outcome == .orderedSame ? lhs.offset < rhs.offset : outcome == .orderedAscending
        }
        return result.map(\.element)
    }

    private static func compare(
        _ left: CardRef, _ right: CardRef, by order: Order, price: (CardRef) -> Decimal?,
        setCompare: (CardRef, CardRef) -> ComparisonResult
    ) -> ComparisonResult {
        switch order {
        case .set:
            return setCompare(left, right)
        case .name:
            let outcome = left.name.localizedStandardCompare(right.name)
            return outcome == .orderedSame ? setCompare(left, right) : outcome
        case .rarity:
            let leftRank = rarityRank(left.rarity), rightRank = rarityRank(right.rarity)
            if leftRank == rightRank { return setCompare(left, right) }
            return leftRank > rightRank ? .orderedAscending : .orderedDescending
        case .value:
            switch (price(left), price(right)) {
            case let (leftPrice?, rightPrice?) where leftPrice != rightPrice:
                return leftPrice > rightPrice ? .orderedAscending : .orderedDescending
            case (.some, nil): return .orderedAscending
            case (nil, .some): return .orderedDescending
            default: return setCompare(left, right)
            }
        }
    }

    /// Lays `slots` into pages of these layouts, in order, empty pockets last.
    /// Nil when they don't fit: the binder would need more pages.
    static func place(_ slots: [Slot], into layouts: [PageLayout]) -> [PageGrid]? {
        guard slots.count <= layouts.reduce(0, { $0 + $1.capacity }) else { return nil }
        var remaining = slots[...]
        return layouts.map { layout in
            let taken = remaining.prefix(layout.capacity)
            remaining = remaining.dropFirst(taken.count)
            return PageGrid(layout: layout, slots: Array(taken))
        }
    }

    /// The binder's pages arranged by `order`, or nil if they wouldn't fit.
    static func arrange(_ grids: [PageGrid], by order: Order, price: (CardRef) -> Decimal? = { _ in nil }) -> [PageGrid]? {
        place(sorted(filledSlots(of: grids), by: order, price: price), into: grids.map(\.layout))
    }

    /// How many cards end up in a different pocket.
    static func movedCount(from before: [PageGrid], to after: [PageGrid]) -> Int {
        zip(before.flatMap(\.slots), after.flatMap(\.slots)).filter { $0.0.card != nil && $0.0 != $0.1 }.count
    }

    /// Higher is rarer. Covers English names and the Japanese codes; anything
    /// unknown sorts with commons.
    static func rarityRank(_ rarity: String?) -> Int {
        let key = (rarity ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        let ranks: [String: Int] = [
            "common": 1, "c": 1, "uncommon": 2, "u": 2,
            "rare": 3, "r": 3, "rare holo": 4, "holo rare": 4,
            "double rare": 5, "rr": 5, "rare holo v": 5, "rare holo vmax": 5, "rare holo vstar": 5,
            "rare holo ex": 5, "rare holo gx": 5, "rare ultra": 6, "ultra rare": 6, "rrr": 6,
            "illustration rare": 7, "ar": 7, "rare secret": 8, "secret rare": 8, "sr": 8,
            "special illustration rare": 9, "sar": 9, "hyper rare": 10, "rare rainbow": 10, "ur": 10,
        ]
        return ranks[key] ?? 0
    }
}
