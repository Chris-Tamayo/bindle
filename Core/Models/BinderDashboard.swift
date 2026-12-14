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
        /// The tier the set was generated at.
        let tier: SetTier
        /// Progress at that tier, with cost to complete.
        let tally: Tally
        /// Progress at each tier up to `tier`, lowest first (PRD v1.4 B:
        /// tiers shown separately). A Master set also shows Standard.
        let tierTallies: [TierTally]
        /// Made from a Pokémon rather than a set (`CustomMasterSet`).
        var isCustom = false
    }

    /// Which set a master-set binder collects, and at what tier.
    struct SetScope: Equatable, Sendable {
        let name: String?
        let language: CardLanguage
        let tier: SetTier
        /// A custom master set's Pokémon (`CustomMasterSet`): it counts their cards, not a set's.
        var species: [String]?
    }

    struct TierTally: Equatable, Sendable {
        let tier: SetTier
        let tally: Tally
    }

    let overall: Tally
    let completeSetInfo: CompleteSet?
    let missing: [WishlistEntry]

    init(
        pages: [WishlistPage],
        prices: [String: CardPrice],
        completeSet: SetScope? = nil
    ) {
        overall = Self.tally(pages.flatMap(\.grid.slots), prices: prices)
        if let completeSet {
            // Older master sets don't know their set name: the whole binder is the set.
            let slots = pages.flatMap(\.grid.slots).filter { slot in
                if let species = completeSet.species {
                    guard let card = slot.card else { return false }
                    return card.language == completeSet.language
                        && CustomMasterSet.matches(card.name, species: species, language: completeSet.language)
                }
                guard let name = completeSet.name, let card = slot.card else { return completeSet.name == nil }
                return card.setName == name && card.language == completeSet.language
            }
            let tallies = completeSet.tier.included.map { TierTally(tier: $0, tally: Self.tally(slots, at: $0, prices: prices)) }
            completeSetInfo = CompleteSet(
                name: completeSet.name ?? "Master set", language: completeSet.language,
                tier: completeSet.tier, tally: tallies.last?.tally ?? Self.tally(slots, prices: prices), tierTallies: tallies,
                isCustom: completeSet.species != nil
            )
        } else {
            completeSetInfo = nil
        }
        missing = Wishlist.entries(pages: pages, items: [])
    }

    /// The binder's headline number: the master set's progress when the
    /// binder has one, so a Jungle set reads "4 of 64", not every card in
    /// the binder; otherwise every card.
    var headline: Tally { completeSetInfo?.tally ?? overall }

    /// "Whole binder: 4 of 70 · 5%", only when other cards sit beside the set.
    var wholeBinderNote: String? {
        guard let set = completeSetInfo, set.tally.total != overall.total else { return nil }
        return "Whole binder: \(overall.label)"
    }

    /// Progress of a master set's slots at one tier. Standard counts each
    /// card once, owned when any of its printings is owned; Master leaves out
    /// printings from outside packs; Grand Master counts every slot.
    static func tally(_ slots: [Slot], at tier: SetTier, prices: [String: CardPrice]) -> Tally {
        let filled = slots.filter { !$0.isEmpty }
        switch tier {
        case .grandMaster:
            return tally(filled, prices: prices)
        case .master:
            return tally(filled.filter { $0.card?.variant.map(CardVariant.fromPacks.contains) ?? true }, prices: prices)
        case .standard:
            var order: [String] = []
            var byCard: [String: Slot] = [:]
            for slot in filled {
                guard let card = slot.card else { continue }
                if let existing = byCard[card.id] {
                    if existing.state != .owned, slot.state == .owned { byCard[card.id] = slot }
                } else {
                    order.append(card.id)
                    byCard[card.id] = slot
                }
            }
            return tally(order.compactMap { byCard[$0] }, prices: prices)
        }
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
