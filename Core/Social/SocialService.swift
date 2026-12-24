import Foundation

/// Result of `like_page`.
struct LikeResult: Decodable, Equatable, Sendable {
    let liked: Bool
    let likeCount: Int
}

/// Result of `save_page`: the copy (in sync shape) and the source's new count.
struct SaveResult: Decodable, Equatable, Sendable {
    /// False when the save didn't count: a repeat save or a self-copy loop.
    let counted: Bool
    let saveCount: Int
    let page: PagePayload
}

/// Result of `bookmark_page`: Save as a bookmark you can undo.
struct BookmarkResult: Decodable, Equatable, Sendable {
    let saved: Bool
    /// People who saved or copied the page, once each.
    let saveCount: Int
}

/// Which pages the signed-in user has liked, copied (`saved`, the server's
/// name from before bookmarks) or saved (`bookmarked`).
struct PageReactions: Equatable, Sendable {
    var liked: Set<UUID>
    var saved: Set<UUID>
    var bookmarked: Set<UUID> = []

    static let none = PageReactions(liked: [], saved: [])
}

extension PageReactions: Decodable {
    private enum CodingKeys: String, CodingKey { case liked, saved, bookmarked }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        liked = try container.decode(Set<UUID>.self, forKey: .liked)
        saved = try container.decode(Set<UUID>.self, forKey: .saved)
        // Servers before the Saved migration don't send it.
        bookmarked = try container.decodeIfPresent(Set<UUID>.self, forKey: .bookmarked) ?? []
    }
}

struct BindleNotification: Decodable, Identifiable, Equatable, Sendable {
    enum Kind: String, Decodable, Sendable {
        case pageSaved = "page_saved"
        case likesMilestone = "likes_milestone"
        case savesMilestone = "saves_milestone"
        case leaderboard
        case moderation
    }

    let id: UUID
    let type: Kind
    let eventCount: Int
    let milestone: Int?
    let body: String?
    let actorUsername: String?
    let pageId: UUID?
    let pageTitle: String?
    let readAt: Date?
    let updatedAt: Date

    var isUnread: Bool { readAt == nil }

    /// "@misty and 3 others saved your page Legendary beasts"
    var text: String {
        let page = pageTitle.map { "“\($0)”" } ?? "your page"
        switch type {
        case .pageSaved:
            let actor = actorUsername.map { "@\($0)" } ?? "Someone"
            let others = eventCount - 1
            let who = others > 0 ? "\(actor) and \(others) other\(others == 1 ? "" : "s")" : actor
            return "\(who) saved \(page)."
        case .likesMilestone:
            return "\(page) reached \(milestone ?? 0) likes."
        case .savesMilestone:
            return "\(page) reached \(milestone ?? 0) saves."
        case .leaderboard, .moderation:
            return body ?? "You have a new notice."
        }
    }
}

struct LeaderboardEntry: Decodable, Identifiable, Equatable, Sendable {
    let rank: Int
    let username: String
    let saves: Int
    let likes: Int
    let bestPageTitle: String?

    var id: String { username }
}

struct Leaderboard: Decodable, Equatable, Sendable {
    let month: Date
    let entries: [LeaderboardEntry]
}

/// Likes, saves, notifications and the leaderboard (PRD Phase 5).
protocol SocialService: Sendable {
    func like(_ pageID: UUID, liked: Bool) async throws -> LikeResult
    /// Saves a copy of `pageID` into `binder` with the device-made `copyID`.
    func save(_ pageID: UUID, copyID: UUID, into binder: BinderPayload) async throws -> SaveResult
    func reactions(for pageIDs: [UUID]) async throws -> PageReactions
    func notifications() async throws -> [BindleNotification]
    func markNotificationsRead() async throws
    func leaderboard() async throws -> Leaderboard
    /// Save (bookmark) or unsave a public page.
    func bookmark(_ pageID: UUID, saved: Bool) async throws -> BookmarkResult
    /// Save or unsave a public binder; returns whether it's saved now.
    func bookmarkBinder(_ binderID: UUID, saved: Bool) async throws -> Bool
    /// Collection › Saved.
    func savedItems() async throws -> SavedItems
    /// The signed-in user's own likes, newest first. Nobody else's can be read.
    func likedPageIDs() async throws -> [UUID]
    /// These pages, in this order, leaving out any that aren't public now.
    func publicPages(_ ids: [UUID]) async throws -> [PublicPage]
}

extension SocialService {
    func bookmark(_ pageID: UUID, saved: Bool) async throws -> BookmarkResult {
        throw SupabaseError.message("Saving isn't available in this build.")
    }

    func bookmarkBinder(_ binderID: UUID, saved: Bool) async throws -> Bool {
        throw SupabaseError.message("Saving isn't available in this build.")
    }

    func savedItems() async throws -> SavedItems { .empty }
    func likedPageIDs() async throws -> [UUID] { [] }
    func publicPages(_ ids: [UUID]) async throws -> [PublicPage] { [] }
}

/// A row of `page_likes`.
private struct PageLikeRow: Decodable {
    let pageID: UUID
    enum CodingKeys: String, CodingKey { case pageID = "page_id" }
}

struct SupabaseSocialService: SocialService {
    let http: SupabaseHTTP
    let accessToken: @Sendable () async throws -> String

    func like(_ pageID: UUID, liked: Bool) async throws -> LikeResult {
        try await call("like_page", ["target": pageID.uuidString, "liked": liked])
    }

    func save(_ pageID: UUID, copyID: UUID, into binder: BinderPayload) async throws -> SaveResult {
        // The server needs the binder before it can put a page in it.
        _ = try await SupabaseSyncRemote(http: http, accessToken: accessToken).push(binder)
        return try await call("save_page", [
            "source": pageID.uuidString, "copy_id": copyID.uuidString, "binder": binder.id.uuidString,
        ])
    }

    func reactions(for pageIDs: [UUID]) async throws -> PageReactions {
        guard !pageIDs.isEmpty else { return .none }
        return try await call("my_page_state", ["page_ids": pageIDs.map(\.uuidString)])
    }

    func notifications() async throws -> [BindleNotification] {
        try await call("my_notifications", [:])
    }

    func markNotificationsRead() async throws {
        _ = try await http.rpc("mark_notifications_read", [:], bearer: try await accessToken())
    }

    func leaderboard() async throws -> Leaderboard {
        let bearer = try? await accessToken()
        let data = try await http.rpc("monthly_leaderboard", [:], bearer: bearer)
        return try decode(data)
    }

    func bookmark(_ pageID: UUID, saved: Bool) async throws -> BookmarkResult {
        try await call("bookmark_page", ["target": pageID.uuidString, "saved": saved])
    }

    func bookmarkBinder(_ binderID: UUID, saved: Bool) async throws -> Bool {
        struct Result: Decodable { let saved: Bool }
        let result: Result = try await call("bookmark_binder", ["target": binderID.uuidString, "saved": saved])
        return result.saved
    }

    func savedItems() async throws -> SavedItems {
        try await call("my_saved", [:])
    }

    /// Reads `page_likes` directly: its row level security returns only the
    /// caller's rows, so likes stay private without a server function.
    func likedPageIDs() async throws -> [UUID] {
        let batch = 1000
        var ids: [UUID] = []
        while true {
            let data = try await http.get("rest/v1/page_likes", query: [
                URLQueryItem(name: "select", value: "page_id"),
                URLQueryItem(name: "order", value: "created_at.desc,page_id"),
                URLQueryItem(name: "limit", value: "\(batch)"),
                URLQueryItem(name: "offset", value: "\(ids.count)"),
            ], bearer: try await accessToken())
            let rows: [PageLikeRow] = try decode(data)
            ids += rows.map(\.pageID)
            if rows.count < batch { return ids }
        }
    }

    func publicPages(_ ids: [UUID]) async throws -> [PublicPage] {
        guard !ids.isEmpty else { return [] }
        let data = try await http.get("rest/v1/public_page_cards", query: [
            URLQueryItem(name: "select", value: PublicPage.columns),
            URLQueryItem(name: "id", value: "in.(\(ids.map(\.uuidString).joined(separator: ",")))"),
        ], bearer: try await accessToken())
        let pages: [PublicPage] = try decode(data)
        let byID = Dictionary(pages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }
    }

    private func call<T: Decodable>(_ function: String, _ params: [String: Any]) async throws -> T {
        let data = try await http.rpc(function, params, bearer: try await accessToken())
        return try decode(data)
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try SupabaseDate.decoder.decode(T.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}

/// Offline stand-in for builds without a backend and UI tests. Counts start
/// from the page's own numbers; nothing leaves the device.
actor FixtureSocialService: SocialService {
    /// Newest first.
    private var liked: [UUID] = []
    private var saved: Set<UUID> = []
    /// Saved pages and binders, newest first.
    private var bookmarks: [UUID] = []
    private var binderBookmarks: [UUID] = []
    private let pages: [UUID: PublicPage]
    private let binders: [UUID: PublicBinder]

    init(discovery: FixtureDiscoveryService = FixtureDiscoveryService()) {
        pages = Dictionary(uniqueKeysWithValues: discovery.pages.map { ($0.id, $0) })
        var binder = discovery.sampleBinder
        binder?.pages = nil
        binders = binder.map { [$0.id: $0] } ?? [:]
    }

    init(pages: [PublicPage]) {
        self.init(discovery: FixtureDiscoveryService(pages: pages))
    }

    func like(_ pageID: UUID, liked isLiked: Bool) async throws -> LikeResult {
        if !isLiked { liked.removeAll { $0 == pageID } } else if !liked.contains(pageID) { liked.insert(pageID, at: 0) }
        let base = pages[pageID]?.likeCount ?? 0
        return LikeResult(liked: isLiked, likeCount: base + (liked.contains(pageID) ? 1 : 0))
    }

    func save(_ pageID: UUID, copyID: UUID, into binder: BinderPayload) async throws -> SaveResult {
        guard let page = pages[pageID] else { throw SupabaseError.message("This page isn't available.") }
        let counted = saved.insert(pageID).inserted
        let payload = PagePayload(
            id: copyID, binderId: binder.id, title: page.title, description: "", tags: page.tags,
            sortOrder: 0, updatedAt: .now, sourcePageId: page.id,
            sourceCreatorUsername: page.isSeed ? nil : page.creatorUsername, grid: page.grid.savedCopy()
        )
        return SaveResult(counted: counted, saveCount: page.saveCount + (saved.contains(pageID) ? 1 : 0), page: payload)
    }

    func reactions(for pageIDs: [UUID]) async throws -> PageReactions {
        PageReactions(
            liked: Set(liked).intersection(pageIDs), saved: saved.intersection(pageIDs),
            bookmarked: Set(bookmarks).intersection(pageIDs)
        )
    }

    func bookmark(_ pageID: UUID, saved isSaved: Bool) async throws -> BookmarkResult {
        guard let page = pages[pageID] else { throw SupabaseError.message("This page isn't available.") }
        bookmarks.removeAll { $0 == pageID }
        if isSaved { bookmarks.insert(pageID, at: 0) }
        let counted = bookmarks.contains(pageID) || saved.contains(pageID)
        return BookmarkResult(saved: isSaved, saveCount: page.saveCount + (counted ? 1 : 0))
    }

    func bookmarkBinder(_ binderID: UUID, saved isSaved: Bool) async throws -> Bool {
        guard binders[binderID] != nil else { throw SupabaseError.message("This binder isn't available.") }
        binderBookmarks.removeAll { $0 == binderID }
        if isSaved { binderBookmarks.insert(binderID, at: 0) }
        return isSaved
    }

    func savedItems() async throws -> SavedItems {
        SavedItems(pages: bookmarks.compactMap { pages[$0] }, binders: binderBookmarks.compactMap { binders[$0] })
    }

    func likedPageIDs() async throws -> [UUID] { liked }
    func publicPages(_ ids: [UUID]) async throws -> [PublicPage] { ids.compactMap { pages[$0] } }

    func notifications() async throws -> [BindleNotification] { [] }
    func markNotificationsRead() async throws {}
    func leaderboard() async throws -> Leaderboard { Leaderboard(month: .now, entries: []) }
}
