import Foundation

/// The binder view's numbers (PRD v1.4 M): overall progress and value,
/// the master set inside the binder, and every missing card. Pure, so the
/// rules are tested without SwiftData.
struct BinderDashboard: Sendable {
    /// Progress for a set of slots: "42 of 50 · 84%".
    struct Tally: Equatable, Sendable {
        let owned: Int
        let total: Int
        let value: PageValue

        var missing: Int { total - owned }
        var percent: Int { total == 0 ? 0 : Int((Double(owned) / Double(total) * 100).rounded(.down)) }
        var fraction: Double { total == 0 ? 0 : Double(owned) / Double(total) }
        var label: String { "\(owned) of \(total) · \(percent)%" }
        /// "$86 to complete", "Complete", or "No price data", never $0.
        var costLabel: String {
            value.costLabel ?? (missing == 0 ? "Complete" : "No price data")
        }
    }

    /// The master set generated in this binder.
    struct CompleteSet: Equatable, Sendable {
        let name: String
        let language: CardLanguage
        /// Only the main-set (Standard) tier exists until variant data is in.
        let tier: String
        let tally: Tally
    }

    let overall: Tally
    let completeSetInfo: CompleteSet?
    let missing: [WishlistEntry]

    init(
        pages: [WishlistPage],
        prices: [String: CardPrice],
        completeSet: (name: String?, language: CardLanguage)? = nil
    ) {
        overall = Self.tally(pages.flatMap(\.grid.slots), prices: prices)
        if let completeSet {
            // Older master sets don't know their set name: the whole binder is the set.
            let slots = pages.flatMap(\.grid.slots).filter { slot in
                guard let name = completeSet.name, let card = slot.card else { return completeSet.name == nil }
                return card.setName == name && card.language == completeSet.language
            }
            completeSetInfo = CompleteSet(
                name: completeSet.name ?? "Master set", language: completeSet.language,
                tier: "Standard", tally: Self.tally(slots, prices: prices)
            )
        } else {
            completeSetInfo = nil
        }
        missing = Wishlist.entries(pages: pages, items: [])
    }

    static func tally(_ slots: [Slot], prices: [String: CardPrice]) -> Tally {
        let filled = slots.filter { !$0.isEmpty }
        let value = PageValue(adding: filled.map { PageValue(single: $0, prices: prices) })
        return Tally(owned: filled.filter { $0.state == .owned }.count, total: filled.count, value: value)
    }
}

extension PageValue {
    /// The value of one slot, for totals over slots from many pages.
    init(single slot: Slot, prices: [String: CardPrice]) {
        var grid = PageGrid(layout: .pocket4)
        if let card = slot.card { grid.setCard(card, at: 0, state: slot.state) }
        self.init(grid: grid, prices: prices)
    }
}
