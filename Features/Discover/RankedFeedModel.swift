import Foundation
import Observation

/// Discover's tabs (owner, 2026-12-15: option A, "feed with tabs").
/// Popular ranks by saves, copies and likes, recent ones counting most; This
/// week ranks by saves in the last 7 days, with MyBinder picks when it's quiet;
/// New is the newest full pages.
enum DiscoverTab: String, CaseIterable, Identifiable, Sendable {
    case popular
    case week
    case new

    var id: String { rawValue }

    var title: String {
        switch self {
        case .popular: "Popular"
        case .week: "This week"
        case .new: "New"
        }
    }
}

/// A ranked, in-order feed for the This week and New tabs: loads in batches
/// from `load(offset, limit)` until a short batch says there's no more.
@MainActor
@Observable
final class RankedFeedModel: DiscoverFeedSource {
    private(set) var pages: [PublicPage] = []
    private(set) var phase: FeedPhase = .loading
    private var isFetching = false
    private var reachedEnd = false
    private let batch: Int
    private let load: @Sendable (_ offset: Int, _ limit: Int) async throws -> [PublicPage]

    init(batch: Int = 20, load: @escaping @Sendable (_ offset: Int, _ limit: Int) async throws -> [PublicPage]) {
        self.batch = batch
        self.load = load
    }

    /// This week shows at least this many pages while there are picks to add.
    static let weekMinimum = 10

    /// This week: the 50 most saved full pages of the last 7 days, in one
    /// load. A quiet week is filled up to `weekMinimum` with MyBinder picks,
    /// which come last and have no rank. Without picks it's just the ranking.
    static func week(_ service: any TopPagesService) -> RankedFeedModel {
        RankedFeedModel(batch: 50) { offset, limit in
            guard offset == 0 else { return [] }
            let ranked = try await service.topPages(.week, limit: limit)
            let missing = weekMinimum - ranked.count
            guard missing > 0 else { return ranked }
            return ranked + ((try? await service.picks(limit: missing)) ?? [])
        }
    }

    /// New: full pages, newest first, 20 at a time.
    static func new(_ service: any TopPagesService) -> RankedFeedModel {
        RankedFeedModel { offset, limit in try await service.newPages(limit: limit, offset: offset) }
    }

    func start() async {
        guard pages.isEmpty, !reachedEnd else { return }
        await loadMore()
    }

    func refresh() async {
        pages = []
        reachedEnd = false
        phase = .loading
        await loadMore()
    }

    func loadMoreIfNeeded(current page: PublicPage) async {
        guard let index = pages.firstIndex(of: page), index >= pages.count - 3 else { return }
        await loadMore()
    }

    /// 1-based rank of a page in this list.
    func rank(of page: PublicPage) -> Int? {
        pages.firstIndex(of: page).map { $0 + 1 }
    }

    /// This week's line above a page: "#1 · 12 saves this week · 3 likes", or
    /// for a pick (no counts for the week) that it isn't ranked.
    func weekCaption(for page: PublicPage) -> String? {
        guard page.periodSaves != nil else { return "Picked by \(AppBrand.name), not ranked" }
        return rank(of: page).map { "#\($0) · \(page.periodLabel(.week))" }
    }

    private func loadMore() async {
        guard !isFetching, !reachedEnd else { return }
        isFetching = true
        defer { isFetching = false }
        // Its own task, as in FeedModel, so a cancelled view task doesn't fail the load.
        let load = load, offset = pages.count, batch = batch
        let fetch = Task { try await load(offset, batch) }
        do {
            let next = try await fetch.value
            let known = Set(pages.map(\.id))
            pages += next.filter { !known.contains($0.id) }
            if next.count < batch { reachedEnd = true }
            phase = .ready
        } catch SupabaseError.offline {
            if pages.isEmpty { phase = .failed(offline: true) }
        } catch {
            if pages.isEmpty { phase = .failed(offline: false) }
        }
    }
}
