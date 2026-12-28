import Foundation

/// A published page as discovery sees it (feed, search by card, profiles).
struct PublicPage: Decodable, Identifiable, Hashable, Sendable {
    let id: UUID
    let creatorId: UUID
    let creatorUsername: String?
    let title: String
    let tags: [String]
    let layout: String
    let publishedAt: Date?
    let saveCount: Int
    let likeCount: Int
    let isSeed: Bool
    let sourceCreatorUsername: String?
    let filled: Int
    let owned: Int
    let languages: [String]
    let capacity: Int
    let grid: PageGrid
    var matchingCards: Int?
    var bucket: String?
    /// Saves and likes in the sort's period (browse_pages), only for pages ranked by them.
    var periodSaves: Int?
    var periodLikes: Int?
    /// The binder the page sits in; its other public pages are the
    /// creator's public binder (public_binder). Nil from older servers.
    var binderId: UUID?

    /// In the feed's personal share: it has cards the user collects, wants or
    /// looked at (the server's "personalized" bucket).
    var isPersonalized: Bool { bucket == "personalized" }

    enum CodingKeys: String, CodingKey {
        case id, title, tags, layout, filled, owned, languages, capacity, grid, bucket
        case creatorId = "creator_id"
        case creatorUsername = "creator_username"
        case publishedAt = "published_at"
        case saveCount = "save_count"
        case likeCount = "like_count"
        case isSeed = "is_seed"
        case sourceCreatorUsername = "source_creator_username"
        case matchingCards = "matching_cards"
        case periodSaves = "period_saves"
        case periodLikes = "period_likes"
        case binderId = "binder_id"
    }

    /// What to select when reading `public_page_cards` directly.
    static let columns = "id,creator_id,creator_username,title,tags,layout,published_at,save_count,like_count,is_seed,"
        + "source_creator_username,filled,owned,languages,capacity,grid,binder_id"

    var progress: PageProgress { PageProgress(owned: owned, wanted: filled - owned, capacity: capacity) }

    /// "@ash"; starter pages say "@mybinder", the account that owns them.
    var creatorLabel: String { creatorUsername.map { "@\($0)" } ?? "Collector" }

    /// Made by MyBinder's own account.
    var isOfficial: Bool { creatorUsername == AppBrand.officialUsername }

    /// "EN", "JP" or "EN + JP".
    var languageLabel: String {
        CardLanguage.label(for: languages.compactMap(CardLanguage.init(rawValue:)))
    }

    /// Mixes English and Japanese cards, so it shows under both filters.
    var isMixedLanguage: Bool { Set(languages).count > 1 }

    var sizeLabel: String { "\(capacity)-pocket" }

    /// "214 saves · 2 likes"
    var countsLabel: String {
        "\(saveCount) save\(saveCount == 1 ? "" : "s") · \(likeCount) like\(likeCount == 1 ? "" : "s")"
    }
}

/// A public binder: one with at least one public page, showing only those
/// pages (owner, 2026-12-15). Lists leave out `pages`; public_binder fills it.
struct PublicBinder: Decodable, Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    var description: String = ""
    let creatorId: UUID
    let creatorUsername: String?
    let pageCount: Int
    var updatedAt: Date?
    /// The first public page's grid, for the row's thumbnail.
    var cover: PageGrid?
    /// Whether the signed-in user saved it; only public_binder says.
    var saved: Bool?
    var pages: [PublicPage]?

    var creatorLabel: String { creatorUsername.map { "@\($0)" } ?? "Collector" }

    /// "@ash · 4 pages"
    var subtitle: String { "\(creatorLabel) · \(pageCount) page\(pageCount == 1 ? "" : "s")" }
}

/// Collection › Saved: pages and binders the user saved that are still public.
struct SavedItems: Decodable, Equatable, Sendable {
    var pages: [PublicPage]
    var binders: [PublicBinder]

    static let empty = SavedItems(pages: [], binders: [])
    var isEmpty: Bool { pages.isEmpty && binders.isEmpty }

    /// What matches a search: pages by card, title or creator, binders by
    /// title or creator (their cards aren't loaded). Empty text matches all.
    func matching(_ text: String) -> SavedItems {
        SavedItems(
            pages: pages.filter { page in
                BinderSearch.match(text, title: page.title, cards: page.grid.cards) != nil
                    || BinderSearch.match(text, title: page.creatorLabel, cards: []) != nil
            },
            binders: binders.filter { binder in
                [binder.title, binder.creatorLabel].contains { BinderSearch.match(text, title: $0, cards: []) != nil }
            }
        )
    }
}

struct CreatorProfile: Decodable, Equatable, Sendable {
    let id: UUID
    let username: String
    let joinedAt: Date
    let pageCount: Int
    let savesReceived: Int
    let likesReceived: Int
    var bestPageTitle: String?

    /// MyBinder's own account, which publishes the starter pages.
    var isOfficial: Bool { username == AppBrand.officialUsername }
}

enum PageSort: String, CaseIterable, Identifiable, Sendable {
    case saves, likes, newest

    var id: String { rawValue }
    var title: String {
        switch self {
        case .saves: "Most saved"
        case .likes: "Most liked"
        case .newest: "Newest"
        }
    }
}

/// What to look for in "pages with this card".
enum CardMatch: Hashable, Sendable {
    /// This exact printing (catalog card ID).
    case exact(String)
    /// Any card of this Pokémon, e.g. "Entei" matches Entei V and Entei ex.
    case species(String)
}

struct PageSearchRequest: Hashable, Sendable {
    var match: CardMatch
    var sort: PageSort = .saves
    var language: CardLanguage?
    var layout: PageLayout?
    var completeOnly = false
    var limit = 20
    var offset = 0
}

enum SpeciesName {
    /// Strips printing suffixes so "Entei V", "Charizard ex" and "Mew VMAX"
    /// search for the Pokémon itself.
    static func from(cardName: String) -> String {
        let suffixes: Set<String> = ["v", "vmax", "vstar", "ex", "gx", "lv.x", "prime", "break", "star", "δ", "◇", "☆"]
        var words = cardName.split(separator: " ").map(String.init)
        while let last = words.last, words.count > 1, suffixes.contains(last.lowercased()) {
            words.removeLast()
        }
        return words.joined(separator: " ")
    }
}
