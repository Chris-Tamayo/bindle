import Foundation

/// Binders tab › Owned: every card you own across your pages, one row per
/// printing, mirroring the Wishlist's all-cards view. Pure rules for tests.
enum OwnedCollection {
    /// A page as the Owned view needs it.
    struct PageInput: Sendable {
        let id: UUID
        let title: String
        /// Nil for a draft that isn't in a binder yet.
        let binderTitle: String?
        let grid: PageGrid
        let updatedAt: Date
        /// Owned cards in a card bank, which has no pockets.
        var bankCards: [CardRef] = []
    }

    /// One owned copy: which page and pocket it sits in.
    struct Place: Hashable, Sendable {
        let pageID: UUID
        let pageTitle: String
        let binderTitle: String?
        let index: Int

        /// "Pulls · Page 1", or "Drafts · Page 1".
        var label: String { "\(binderTitle ?? "Drafts") · \(pageTitle)" }
    }

    /// One printing you own, with every place it lives.
    struct Entry: Identifiable, Hashable, Sendable {
        let card: CardRef
        let places: [Place]
        /// When its newest page last changed. Pockets have no dates of their
        /// own, so this stands in for "recently added".
        let lastChanged: Date
        /// Copies and condition from the Owned library (K3), if recorded.
        var record: CopiesRecord?

        var id: String { card.printingKey }
        /// Recorded copies, else one, however many pockets show it.
        var copies: Int { CopiesRecord.copies(recorded: record?.quantity, pockets: places.count) }
        var condition: CardCondition? { record?.condition }

        /// "Pulls · Page 1", or "2 copies · Pulls · Page 1, Drafts · Page 3".
        var placeSummary: String {
            let labels = Array(NSOrderedSet(array: places.map(\.label))) as? [String] ?? []
            let list = labels.prefix(2).joined(separator: ", ") + (labels.count > 2 ? " and \(labels.count - 2) more" : "")
            let extra = copies > places.count ? " (\(places.count) in pockets)" : ""
            return copies == 1 ? list : "\(copies) copies\(extra) · \(list)"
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

    /// Owned pockets grouped by printing, in page order (newest page first).
    static func entries(_ pages: [PageInput], records: [String: CopiesRecord] = [:]) -> [Entry] {
        var order: [String] = []
        var cards: [String: CardRef] = [:]
        var places: [String: [Place]] = [:]
        var changed: [String: Date] = [:]
        for page in pages.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let slots = page.grid.slots + page.bankCards.map { Slot(card: $0, state: .owned) }
            for (index, slot) in slots.enumerated() {
                guard slot.state == .owned, let card = slot.card else { continue }
                let key = card.printingKey
                if cards[key] == nil {
                    order.append(key)
                    cards[key] = card
                }
                places[key, default: []].append(
                    Place(pageID: page.id, pageTitle: page.title, binderTitle: page.binderTitle, index: index)
                )
                changed[key] = max(changed[key] ?? .distantPast, page.updatedAt)
            }
        }
        return order.compactMap { key in
            cards[key].map {
                Entry(card: $0, places: places[key] ?? [], lastChanged: changed[key] ?? .distantPast, record: records[key])
            }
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

    /// Market value of every owned copy, and how many copies had a price.
    static func value(_ entries: [Entry], prices: [String: CardPrice]) -> (amount: Decimal, priced: Int) {
        entries.reduce((Decimal(0), 0)) { total, entry in
            guard let price = prices[entry.card.printingKey]?.marketPrice else { return total }
            return (total.0 + price * Decimal(entry.copies), total.1 + entry.copies)
        }
    }

    /// Set names among owned cards, for the set filter.
    static func setNames(_ entries: [Entry]) -> [String] {
        Array(Set(entries.map(\.card.setName))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
