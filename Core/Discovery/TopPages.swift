import Foundation

/// Top pages' periods (owner, 2026-12-15: "top weekly", "top monthly", etc.).
/// Week and month are the last 7 and 30 days (migration 20261226000000_top_pages).
enum TopPeriod: String, CaseIterable, Sendable {
    case week
    case month
    case all

    var title: String {
        switch self {
        case .week: "This week"
        case .month: "This month"
        case .all: "All time"
        }
    }

    /// " this week", " this month", "" for all time: after "12 saves".
    var suffix: String {
        switch self {
        case .week: " this week"
        case .month: " this month"
        case .all: ""
        }
    }
}

/// The most saved public pages in a period, then most liked; and the newest
/// pages, for Discover's New tab. Both list full pages only (every pocket
/// filled, migration 20261228000000_discover_tabs).
protocol TopPagesService: Sendable {
    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage]
    func newPages(limit: Int, offset: Int) async throws -> [PublicPage]
    /// MyBinder starter pages in this week's order, to fill a quiet This week
    /// (migration 20261231001000_popular_and_picks).
    func picks(limit: Int) async throws -> [PublicPage]
}

extension TopPagesService {
    /// False only when the backend doesn't have Top yet (not when offline), so
    /// Discover can leave out the entry quietly.
    func isAvailable() async -> Bool {
        do {
            _ = try await topPages(.week, limit: 1)
            return true
        } catch SupabaseError.offline {
            return true
        } catch {
            return false
        }
    }

    /// As `isAvailable`, for New's `new_pages` function.
    func isNewAvailable() async -> Bool {
        do {
            _ = try await newPages(limit: 1, offset: 0)
            return true
        } catch SupabaseError.offline {
            return true
        } catch {
            return false
        }
    }

    /// No New list unless a service has one, as for a backend without it.
    func newPages(limit: Int, offset: Int) async throws -> [PublicPage] {
        throw SupabaseError.server(status: 404)
    }

    /// No picks unless a service has them, as for a backend without them.
    func picks(limit: Int) async throws -> [PublicPage] {
        throw SupabaseError.server(status: 404)
    }
}

extension PublicPage {
    /// "12 saves this week · 3 likes"
    func periodLabel(_ period: TopPeriod) -> String {
        let saves = periodSaves ?? saveCount
        let likes = periodLikes ?? likeCount
        return "\(saves) save\(saves == 1 ? "" : "s")\(period.suffix) · \(likes) like\(likes == 1 ? "" : "s")"
    }
}

struct SupabaseTopPagesService: TopPagesService {
    let http: SupabaseHTTP
    var accessToken: @Sendable () async -> String?

    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage] {
        try await call("top_pages", ["period": period.rawValue, "page_size": limit])
    }

    func newPages(limit: Int, offset: Int) async throws -> [PublicPage] {
        try await call("new_pages", ["page_size": limit, "page_offset": offset])
    }

    func picks(limit: Int) async throws -> [PublicPage] {
        try await call("discover_picks", ["page_size": limit])
    }

    private func call(_ function: String, _ params: [String: Any]) async throws -> [PublicPage] {
        let data = try await http.rpc(function, params, bearer: await accessToken())
        do {
            return try SupabaseDate.decoder.decode([PublicPage].self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}

/// Ranked sample pages for builds without a backend and UI tests. Counts are
/// made up for the fixture only; the real list never ranks seed pages.
struct FixtureTopPagesService: TopPagesService {
    var pages = FixtureDiscoveryService().pages

    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage] {
        let scale = [TopPeriod.week: 1, .month: 4, .all: 12][period] ?? 1
        // A quiet week: the rest of the sample pages show as picks.
        let ordered = period == .week ? Array(pages.prefix(3)) : pages.reversed()
        return ordered.prefix(limit).enumerated().map { index, page in
            var page = page
            page.periodSaves = (ordered.count - index) * scale
            page.periodLikes = (ordered.count - index) * scale * 2
            return page
        }
    }

    func picks(limit: Int) async throws -> [PublicPage] {
        Array(pages.dropFirst(3).prefix(limit))
    }

    /// Newest first. Sample pages aren't full; the real list only has full pages.
    func newPages(limit: Int, offset: Int) async throws -> [PublicPage] {
        Array(pages.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }.dropFirst(offset).prefix(limit))
    }
}

/// No Top list: a backend without the function, for UI tests (`-no-top`).
struct UnavailableTopPagesService: TopPagesService {
    func topPages(_ period: TopPeriod, limit: Int) async throws -> [PublicPage] {
        throw SupabaseError.server(status: 404)
    }
}
