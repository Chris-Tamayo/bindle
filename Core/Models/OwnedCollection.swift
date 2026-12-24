import Foundation

/// Collection tab › Owned: every card you own, one row per printing, mirroring
/// the Wishlist's all-cards view. Each counts once, however many pages show it.
/// Pure rules for tests.
enum OwnedCollection {
    /// A card from the owned list (`OwnedCard`).
    struct Owned: Sendable {
        let card: CardRef
        var condition: CardCondition?
        /// Nil for one owned before the list kept dates.
        var changedAt: Date?
    }

    /// A page as the Owned view needs it.
    struct PageInput: Sendable {
        let id: UUID
        let title: String
        /// Nil for a draft that isn't in a binder yet.
        let binderTitle: String?
        let grid: PageGrid
        let updatedAt: Date
        /// Cards you own in a card bank, which has no pockets.
        var bankCards: [CardRef] = []
    }

    /// A page and pocket that shows the card.
    struct Place: Hashable, Sendable {
        let pageID: UUID
        let pageTitle: String
        let binderTitle: String?
        let index: Int

        /// "Pulls · Page 1", or "Drafts · Page 1".
        var label: String { "\(binderTitle ?? "Drafts") · \(pageTitle)" }
    }

    /// One printing you own, with every place that shows it.
    struct Entry: Identifiable, Hashable, Sendable {
        let card: CardRef
        let places: [Place]
        /// When you marked it owned, or for older cards when its newest page changed.
        let lastChanged: Date
        var condition: CardCondition?

        var id: String { card.printingKey }

        /// "Pulls · Page 1, Drafts · Page 3", or "Not on a page".
        var placeSummary: String {
            let labels = Array(NSOrderedSet(array: places.map(\.label))) as? [String] ?? []
            guard !labels.isEmpty else { return "Not on a page" }
            return labels.prefix(2).joined(separator: ", ") + (labels.count > 2 ? " and \(labels.count - 2) more" : "")
        }
    }

    enum Sort: String, CaseIterable, Identifiable, Sendable {
        case set, name, price, recent

        var id: String { rawValue }
        var title: String {
            switch self {
            case .set: "By set"
            case .name: "By name"
            case .price: "Price, high to low"
            case .recent: "Recently added"
            }
        }
    }

    struct Filter: Equatable, Sendable {
        var text = ""
        var language: CardLanguage?
        var setName: String?

        var isActive: Bool { !text.trimmingCharacters(in: .whitespaces).isEmpty || language != nil || setName != nil }
    }

    /// Every owned card with its places, newest page first. A card you own both
    /// in a named printing and with none named is one card, the named one.
    static func entries(_ owned: [Owned], pages: [PageInput]) -> [Entry] {
        var named: [String: String] = [:]
        for card in owned.map(\.card) where card.variant != nil {
            named[card.id] = min(named[card.id] ?? card.printingKey, card.printingKey)
        }
        var places: [String: [Place]] = [:]
        var changed: [String: Date] = [:]
        for page in pages.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let slots = page.grid.slots + page.bankCards.map { Slot(card: $0, state: .owned) }
            for (index, slot) in slots.enumerated() {
                guard slot.state == .owned, let card = slot.card else { continue }
                let key = card.variant == nil ? named[card.id] ?? card.printingKey : card.printingKey
                places[key, default: []].append(
                    Place(pageID: page.id, pageTitle: page.title, binderTitle: page.binderTitle, index: index)
                )
                changed[key] = max(changed[key] ?? .distantPast, page.updatedAt)
            }
        }
        return owned.filter { $0.card.variant != nil || named[$0.card.id] == nil }.map { item in
            let key = item.card.printingKey
            return Entry(card: item.card, places: places[key] ?? [],
                         lastChanged: item.changedAt ?? changed[key] ?? .distantPast, condition: item.condition)
        }
    }

    static func apply(_ entries: [Entry], filter: Filter, sort: Sort, prices: [String: CardPrice]) -> [Entry] {
        sorted(entries.filter { matches($0, filter) }, by: sort, prices: prices)
    }

    /// Text matches the card's name, set or number.
    static func matches(_ entry: Entry, _ filter: Filter) -> Bool {
        let card = entry.card
        if let language = filter.language, card.language != language { return false }
        if let setName = filter.setName, card.setName != setName { return false }
        let text = filter.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return true }
        return SearchNormalizer.matches(text, in: card.name)
            || SearchNormalizer.matches(text, in: card.setName)
            || SearchNormalizer.matches(text, in: card.number)
    }

    static func sorted(_ entries: [Entry], by sort: Sort, prices: [String: CardPrice]) -> [Entry] {
        entries.sorted { lhs, rhs in
            switch sort {
            case .set:
                if lhs.card.setName != rhs.card.setName {
                    return lhs.card.setName.localizedStandardCompare(rhs.card.setName) == .orderedAscending
                }
                if lhs.card.number != rhs.card.number {
                    return lhs.card.number.localizedStandardCompare(rhs.card.number) == .orderedAscending
                }
                return byName(lhs, rhs)
            case .name:
                return lhs.card.name == rhs.card.name ? lhs.lastChanged > rhs.lastChanged : byName(lhs, rhs)
            case .price:
                // Unpriced cards last, never as $0.
                let left = prices[lhs.card.printingKey]?.marketPrice
                let right = prices[rhs.card.printingKey]?.marketPrice
                switch (left, right) {
                case let (left?, right?) where left != right: return left > right
                case (_?, nil): return true
                case (nil, _?): return false
                default: return byName(lhs, rhs)
                }
            case .recent:
                return lhs.lastChanged == rhs.lastChanged ? byName(lhs, rhs) : lhs.lastChanged > rhs.lastChanged
            }
        }
    }

    private static func byName(_ lhs: Entry, _ rhs: Entry) -> Bool {
        lhs.card.name.localizedStandardCompare(rhs.card.name) == .orderedAscending
    }

    /// Market value of what you own, each card once, and how many had a price.
    static func value(_ entries: [Entry], prices: [String: CardPrice]) -> (amount: Decimal, priced: Int) {
        let priced = entries.compactMap { prices[$0.card.printingKey]?.marketPrice }
        return (priced.reduce(0, +), priced.count)
    }

    /// Set names among owned cards, for the set filter.
    static func setNames(_ entries: [Entry]) -> [String] {
        Array(Set(entries.map(\.card.setName))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

extension OwnedCollection.Owned {
    /// Nil for a card marked wanted since.
    init?(_ record: OwnedCard) {
        guard record.isOwned, let card = record.card else { return nil }
        self.init(card: card, condition: record.condition,
                  changedAt: record.editedAt == OwnedCard.unknownDate ? nil : record.editedAt)
    }
}
