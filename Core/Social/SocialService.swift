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

/// Which pages the signed-in user has liked or saved.
struct PageReactions: Decodable, Equatable, Sendable {
    var liked: Set<UUID>
    var saved: Set<UUID>

    static let none = PageReactions(liked: [], saved: [])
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
    private var liked: Set<UUID> = []
    private var saved: Set<UUID> = []
    private let pages: [UUID: PublicPage]

    init(pages: [PublicPage] = FixtureDiscoveryService().pages) {
        self.pages = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
    }

    func like(_ pageID: UUID, liked isLiked: Bool) async throws -> LikeResult {
        if isLiked { liked.insert(pageID) } else { liked.remove(pageID) }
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
        PageReactions(liked: liked.intersection(pageIDs), saved: saved.intersection(pageIDs))
    }

    func notifications() async throws -> [BindleNotification] { [] }
    func markNotificationsRead() async throws {}
    func leaderboard() async throws -> Leaderboard { Leaderboard(month: .now, entries: []) }
}
