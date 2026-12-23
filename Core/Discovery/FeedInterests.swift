import Foundation
import SwiftData

/// The names the shuffle feed's "personalized" share looks for (PRD: Feed
/// composition, ranking: "affinity for species/cards the user owns, wants,
/// searched, liked, or saved"). The server matches them against the card
/// names on public pages; for a signed-in user it also adds their synced
/// cards. Sent from the device, so a signed-out collector gets a personal
/// feed too. Stays on the device apart from the feed request itself.
enum FeedInterests {
    /// The server takes at most this many; the most telling come first.
    static let limit = 150

    /// Names in priority order, de-duplicated without regard to case or
    /// accents: wishlist, then cards on liked pages, cards looked at, and cards
    /// in the user's own binders.
    static func names(
        wishlist: [String],
        liked: [String],
        viewed: [String],
        binders: [String]
    ) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for name in wishlist + liked + viewed + binders {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            guard !trimmed.isEmpty, seen.insert(key).inserted else { continue }
            result.append(trimmed)
            if result.count == limit { break }
        }
        return result
    }

    /// Everything on this device, read now: called for each feed request.
    @MainActor
    static func current(context: ModelContext, log: InterestLog = .standard) -> [String] {
        let wishlist = ((try? context.fetch(FetchDescriptor<WishlistItem>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        ))) ?? []).compactMap { $0.card?.name }
        let pages = (try? context.fetch(FetchDescriptor<Page>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        ))) ?? []
        return names(
            wishlist: wishlist,
            liked: log.liked,
            viewed: log.viewed,
            binders: pages.flatMap { $0.grid.cards.map(\.name) }
        )
    }
}

/// Cards the user showed interest in that aren't in their binders: the
/// cards on pages they liked, and cards they opened. Most recent first,
/// kept short, on this device only.
struct InterestLog: Sendable {
    static let standard = InterestLog(defaults: .standard)
    static let likedKey = "interests.liked"
    static let viewedKey = "interests.viewed"
    static let cap = 40

    nonisolated(unsafe) let defaults: UserDefaults

    var liked: [String] { defaults.stringArray(forKey: Self.likedKey) ?? [] }
    var viewed: [String] { defaults.stringArray(forKey: Self.viewedKey) ?? [] }

    /// A liked page: its cards, most of them, count as interest.
    func recordLike(of cards: [CardRef]) {
        record(cards.map(\.name), key: Self.likedKey)
    }

    /// A card opened from search or anywhere else.
    func recordView(of card: CardRef) {
        record([card.name], key: Self.viewedKey)
    }

    /// Settings › Clear viewing history: forgets the cards opened, keeps the likes.
    func clearViewed() {
        defaults.removeObject(forKey: Self.viewedKey)
    }

    /// Forgets both lists, for UI tests.
    func reset() {
        defaults.removeObject(forKey: Self.likedKey)
        defaults.removeObject(forKey: Self.viewedKey)
    }

    private func record(_ names: [String], key: String) {
        let fresh = names.filter { !$0.isEmpty }
        guard !fresh.isEmpty else { return }
        var list = fresh + (defaults.stringArray(forKey: key) ?? []).filter { !fresh.contains($0) }
        var unique: [String] = []
        for name in list where !unique.contains(name) { unique.append(name) }
        list = Array(unique.prefix(Self.cap))
        defaults.set(list, forKey: key)
    }
}
