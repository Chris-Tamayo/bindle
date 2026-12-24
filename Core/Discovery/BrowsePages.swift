import Foundation

/// How Discover orders its pages (owner, 2026-12-23): Popular, most saved in a
/// period, or newest. Week and month are the last 7 and 30 days. "Most owned"
/// is only for the Owned filter.
enum BrowseSort: String, CaseIterable, Identifiable, Sendable {
    case owned, popular, week, month, all, newest

    /// What the sort sheet offers.
    static func options(ownedOnly: Bool) -> [BrowseSort] {
        ownedOnly ? allCases : allCases.filter { $0 != .owned }
    }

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
    /// Only pages with a card the viewer owns.
    var ownedOnly = false
    var limit = 20
    var offset = 0
}
