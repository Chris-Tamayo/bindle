import Foundation
import SwiftData

/// A card wanted on its own, not attached to a page (PRD: Wishlist).
/// Kept on this device in Phase 6.
@Model
final class WishlistItem {
    @Attribute(.unique) var id: UUID
    var cardData: Data
    /// Stored for later price alerts (v2); no alerts yet.
    var targetPriceCents: Int?
    var createdAt: Date

    init(card: CardRef, now: Date = .now) {
        id = UUID()
        cardData = (try? JSONEncoder().encode(card)) ?? Data()
        createdAt = now
    }

    var card: CardRef? { try? JSONDecoder().decode(CardRef.self, from: cardData) }
}

/// One wanted card in the wishlist.
struct WishlistEntry: Identifiable, Hashable, Sendable {
    enum Source: Hashable, Sendable {
        /// A wanted slot on a page.
        case slot(pageID: UUID, index: Int)
        case standalone(itemID: UUID)
    }

    let source: Source
    let card: CardRef
    let pageTitle: String?
    let binderTitle: String?
    let addedAt: Date

    /// Where the card is wanted, "Pulls · Page 3"; nil for a card added on its own.
    var location: String? {
        pageTitle.map { page in [binderTitle, page].compactMap { $0 }.joined(separator: " · ") }
    }

    var id: String {
        switch source {
        case .slot(let page, let index): "\(page)-\(index)"
        case .standalone(let item): item.uuidString
        }
    }
}

/// A standalone item as the wishlist needs it.
struct WishlistStandalone: Sendable {
    let id: UUID
    let card: CardRef
    let createdAt: Date
}

/// A page as the wishlist needs it, so the rules are testable without SwiftData.
struct WishlistPage: Sendable {
    let id: UUID
    let title: String
    let binderTitle: String
    let grid: PageGrid
    let updatedAt: Date
}

enum WishlistSort: String, CaseIterable, Identifiable, Sendable {
    case priceHigh, priceLow, set, binder, page, recent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .priceHigh: "Price: high to low"
        case .priceLow: "Price: low to high"
        case .set: "Set"
        case .binder: "Binder"
        case .page: "Page"
        case .recent: "Recently added"
        }
    }
}

/// Price bands for the wishlist filter. Cards without a price are left
/// out of any band, never treated as $0.
enum WishlistPriceRange: String, CaseIterable, Identifiable, Sendable {
    case any, under5, from5to20, from20to50, over50

    var id: String { rawValue }
    var title: String {
        switch self {
        case .any: "Any price"
        case .under5: "Under $5"
        case .from5to20: "$5 to $20"
        case .from20to50: "$20 to $50"
        case .over50: "Over $50"
        }
    }

    func contains(_ price: Decimal?) -> Bool {
        guard self != .any else { return true }
        guard let price else { return false }
        switch self {
        case .any: return true
        case .under5: return price < 5
        case .from5to20: return price >= 5 && price < 20
        case .from20to50: return price >= 20 && price < 50
        case .over50: return price >= 50
        }
    }
}

/// Wishlist filters (PRD v1.4 N): set, card language and price band.
struct WishlistFilter: Equatable, Sendable {
    var language: CardLanguage?
    var setName: String?
    var price: WishlistPriceRange = .any

    var isActive: Bool { language != nil || setName != nil || price != .any }

    func matches(_ entry: WishlistEntry, prices: [String: CardPrice]) -> Bool {
        if let language, entry.card.language != language { return false }
        if let setName, entry.card.setName != setName { return false }
        return price.contains(prices[entry.card.printingKey]?.marketPrice)
    }

    /// "JP · Base Set · Under $5"
    var summary: String {
        var parts: [String] = []
        if let language { parts.append(language.shortLabel) }
        if let setName { parts.append(setName) }
        if price != .any { parts.append(price.title) }
        return parts.joined(separator: " · ")
    }
}

struct WishlistGroup: Identifiable, Sendable {
    let title: String
    let entries: [WishlistEntry]
    let total: Decimal
    let priced: Int

    var id: String { title }

    /// "$42 to complete" plus "· based on 3 of 4 cards" when some are unpriced.
    var totalLabel: String {
        guard priced > 0 else { return "No price data" }
        let base = "\(Money.format(total)) to complete"
        return priced < entries.count ? "\(base) · based on \(priced) of \(entries.count) cards" : base
    }
}

enum Wishlist {
    /// Every wanted slot plus standalone items (PRD: every wanted slot appears automatically).
    static func entries(pages: [WishlistPage], items: [WishlistStandalone]) -> [WishlistEntry] {
        let slots = pages.flatMap { page in
            page.grid.slots.enumerated().compactMap { index, slot -> WishlistEntry? in
                guard slot.state == .wanted, let card = slot.card else { return nil }
                return WishlistEntry(
                    source: .slot(pageID: page.id, index: index), card: card,
                    pageTitle: page.title, binderTitle: page.binderTitle, addedAt: page.updatedAt
                )
            }
        }
        let standalone = items.map {
            WishlistEntry(source: .standalone(itemID: $0.id), card: $0.card, pageTitle: nil, binderTitle: nil, addedAt: $0.createdAt)
        }
        return slots + standalone
    }

    /// Groups by card set, for a binder's Missing list (not a wishlist tab).
    static func groupsBySet(_ entries: [WishlistEntry], sort: WishlistSort, prices: [String: CardPrice]) -> [WishlistGroup] {
        groups(entries, sort: sort, prices: prices) { $0.card.setName }
    }

    private static func groups(
        _ entries: [WishlistEntry], sort: WishlistSort, prices: [String: CardPrice], key: (WishlistEntry) -> String
    ) -> [WishlistGroup] {
        let keyed = Dictionary(grouping: entries, by: key)
        return keyed.map { title, members in
            let priced = members.compactMap { prices[$0.card.printingKey]?.marketPrice }
            return WishlistGroup(
                title: title, entries: sorted(members, by: sort, prices: prices),
                total: priced.reduce(0, +), priced: priced.count
            )
        }
        .sorted { lhs, rhs in
            switch sort {
            case .priceHigh: lhs.total == rhs.total ? lhs.title < rhs.title : lhs.total > rhs.total
            case .priceLow: lhs.total == rhs.total ? lhs.title < rhs.title : lhs.total < rhs.total
            default: lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
    }

    static func sorted(_ entries: [WishlistEntry], by sort: WishlistSort, prices: [String: CardPrice]) -> [WishlistEntry] {
        entries.sorted { lhs, rhs in
            switch sort {
            case .priceHigh, .priceLow:
                let left = prices[lhs.card.printingKey]?.marketPrice
                let right = prices[rhs.card.printingKey]?.marketPrice
                return priceOrder(left, right, descending: sort == .priceHigh) ?? (lhs.card.name < rhs.card.name)
            case .set:
                return lhs.card.setName == rhs.card.setName
                    ? CardRef.setOrder(lhs.card, rhs.card)
                    : lhs.card.setName < rhs.card.setName
            case .binder:
                return placeOrder(lhs, rhs, keys: [\.binderTitle, \.pageTitle])
            case .page:
                return placeOrder(lhs, rhs, keys: [\.pageTitle, \.binderTitle])
            case .recent:
                return lhs.addedAt > rhs.addedAt
            }
        }
    }

    /// Binder and page names in natural order ("Page 2" before "Page 10"),
    /// standalone cards last, then pocket order on the same page.
    private static func placeOrder(_ lhs: WishlistEntry, _ rhs: WishlistEntry, keys: [KeyPath<WishlistEntry, String?>]) -> Bool {
        for key in keys {
            switch (lhs[keyPath: key], rhs[keyPath: key]) {
            case let (left?, right?) where left != right:
                return left.localizedStandardCompare(right) == .orderedAscending
            case (.some, nil): return true
            case (nil, .some): return false
            default: continue
            }
        }
        switch (lhs.source, rhs.source) {
        case let (.slot(leftPage, left), .slot(rightPage, right)):
            return leftPage == rightPage ? left < right : leftPage.uuidString < rightPage.uuidString
        default: return lhs.addedAt > rhs.addedAt
        }
    }

    /// Price order with unpriced cards last either way; nil when tied.
    private static func priceOrder(_ left: Decimal?, _ right: Decimal?, descending: Bool) -> Bool? {
        switch (left, right) {
        case let (left?, right?) where left != right: descending ? left > right : left < right
        case (.some, nil): true
        case (nil, .some): false
        default: nil
        }
    }

    /// Total cost to complete everything with a price, and how many were priced.
    static func total(_ entries: [WishlistEntry], prices: [String: CardPrice]) -> (amount: Decimal, priced: Int) {
        let priced = entries.compactMap { prices[$0.card.printingKey]?.marketPrice }
        return (priced.reduce(0, +), priced.count)
    }

    /// Plain-text checklist for the share sheet (PRD: MVP may share plain text),
    /// one line per card in the list's order, with where it's wanted.
    static func checklist(_ entries: [WishlistEntry], prices: [String: CardPrice]) -> String {
        entries.map { entry in
            let price = prices[entry.card.printingKey].map { " — \(Money.format($0.marketPrice))" } ?? ""
            let place = entry.location.map { " (\($0))" } ?? ""
            return "☐ \(entry.card.name) · \(entry.card.subtitle) · \(entry.card.language.shortLabel)\(price)\(place)"
        }
        .joined(separator: "\n")
    }
}

/// Marking a wishlist card obtained (PRD: ask whether to mark every matching
/// slot or only the selected one; default to the selected slot).
@MainActor
struct WishlistActions {
    let context: ModelContext

    /// Wanted slots across all pages holding this exact printing.
    func matchingSlotCount(for card: CardRef) -> Int {
        allPages().reduce(0) { count, page in
            count + page.grid.slots.filter { $0.state == .wanted && $0.card?.printingKey == card.printingKey }.count
        }
    }

    func markObtained(_ entry: WishlistEntry, everywhere: Bool) {
        let pages = allPages()
        switch entry.source {
        case .slot(let pageID, let index):
            if let page = pages.first(where: { $0.id == pageID }) {
                var grid = page.grid
                grid.markOwned(at: index)
                page.grid = grid
            }
        case .standalone(let itemID):
            let items = (try? context.fetch(FetchDescriptor<WishlistItem>())) ?? []
            for item in items where item.id == itemID { context.delete(item) }
        }
        if everywhere {
            for page in pages {
                var grid = page.grid
                let indexes = grid.slots.indices.filter {
                    grid.slots[$0].state == .wanted && grid.slots[$0].card?.printingKey == entry.card.printingKey
                }
                guard !indexes.isEmpty else { continue }
                for index in indexes { grid.markOwned(at: index) }
                page.grid = grid
            }
        }
        BinderStore(context: context).persist()
        // A pocket marked owned takes the same printing off the wishlist too.
        if case .slot = entry.source { OwnedMoves(context: context).cardsBecameOwned([entry.card]) }
    }

    func add(_ card: CardRef) {
        context.insert(WishlistItem(card: card))
        BinderStore(context: context).persist()
    }

    private func allPages() -> [Page] {
        (try? context.fetch(FetchDescriptor<Page>())) ?? []
    }
}
