import Foundation

/// How Discover orders its pages (owner, 2026-12-23): Popular, most saved in a
/// period, or newest. Week and month are the last 7 and 30 days. "Most owned"
/// is only for My cards, and the app sorts it: the server doesn't know it.
enum BrowseSort: String, CaseIterable, Identifiable, Sendable {
    case owned, popular, week, month, all, newest

    /// What the sort sheet offers.
    static func options(ownedOnly: Bool) -> [BrowseSort] {
        ownedOnly ? allCases : allCases.filter { $0 != .owned }
    }

    /// What to ask the server for: Popular breaks Most owned's ties.
    var onServer: BrowseSort { self == .owned ? .popular : self }

    var id: String { rawValue }

    /// On the sort button.
    var title: String {
        switch self {
        case .owned: "Most owned"
        case .popular: "Popular"
        case .week: "This week"
        case .month: "This month"
        case .all: "All time"
        case .newest: "Newest"
        }
    }

    /// In the sort sheet.
    var longTitle: String {
        switch self {
        case .owned, .popular, .newest: title
        case .week: "Most saved this week"
        case .month: "Most saved this month"
        case .all: "Most saved of all time"
        }
    }

    /// Most saved in a period; Popular and Newest aren't.
    var isMostSaved: Bool { self == .week || self == .month || self == .all }

    /// "12 saves this week" for a page ranked by its saves in the period, else nil.
    func savesLabel(for page: PublicPage) -> String? {
        guard isMostSaved, let saves = page.periodSaves else { return nil }
        let period = self == .all ? "" : " " + title.lowercased()
        return "\(saves) save\(saves == 1 ? "" : "s")\(period)"
    }

    /// Said above the list when nothing is ranked in the period yet, so the
    /// pages that fill it in don't pass for the most saved.
    func quietNote(for pages: [PublicPage]) -> String? {
        guard isMostSaved, let first = pages.first, first.periodSaves == nil else { return nil }
        let period = self == .all ? "" : " " + title.lowercased()
        // Starter pages can have saves of their own, but are never ranked by them.
        return "Nobody has saved a collector's page\(period) yet. These are in Popular order."
    }
}

/// What Discover lists: every full public page, or those with a Pokémon,
/// narrowed by language, page size and the viewer's own cards.
struct BrowseRequest: Hashable, Sendable {
    var sort: BrowseSort = .popular
    var species = ""
    var language: CardLanguage?
    var layout: PageLayout?
    /// Only pages with a card the viewer owns. The app applies it, not the server.
    var ownedOnly = false
    var limit = 20
    var offset = 0
}

/// Discover's "My cards": pages with at least one card the viewer owns.
enum OwnedPages {
    /// `pages` with an owned card, in the same order or the most complete first.
    static func filter(_ pages: [PublicPage], owned: Set<String>, mostOwnedFirst: Bool) -> [PublicPage] {
        let matches = pages.compactMap { page -> (page: PublicPage, share: Double)? in
            let cards = page.grid.cards
            let count = cards.filter { owned.contains($0.id) }.count
            return count > 0 ? (page, Double(count) / Double(cards.count)) : nil
        }
        guard mostOwnedFirst else { return matches.map(\.page) }
        // Ties keep the order they came in.
        return matches.enumerated()
            .sorted { ($1.element.share, $0.offset) < ($0.element.share, $1.offset) }
            .map(\.element.page)
    }
}
