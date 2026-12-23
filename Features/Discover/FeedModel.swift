import Foundation
import Observation

/// Loading state shared by every Discover feed tab.
enum FeedPhase: Equatable {
    case loading
    case ready
    case failed(offline: Bool)
}

/// What Discover's paging feed needs from a tab's model: Popular is
/// `FeedModel`, This week and New are `RankedFeedModel`.
@MainActor
protocol DiscoverFeedSource: AnyObject, Observable {
    var pages: [PublicPage] { get }
    var phase: FeedPhase { get }
    func start() async
    func refresh() async
    func loadMoreIfNeeded(current page: PublicPage) async
}

extension DiscoverFeedSource {
    /// Thumbnails for the next two pages, to prefetch while this one is on screen.
    func upcomingThumbnails(after page: PublicPage) -> [URL] {
        guard let index = pages.firstIndex(of: page) else { return [] }
        return pages.dropFirst(index + 1).prefix(2).flatMap { $0.grid.cards.compactMap(\.thumbnailURL) }
    }
}

/// Popular's session state (`shuffle_feed`): pages shown so far, paging, and the
/// loading / offline states (PRD: Shuffle feed, Q28, Q29). Discover's Popular tab.
@MainActor
@Observable
final class FeedModel: DiscoverFeedSource {
    typealias Phase = FeedPhase

    private(set) var pages: [PublicPage] = []
    private(set) var phase: Phase = .loading
    private var isFetching = false
    private let discovery: any DiscoveryService
    private let interests: @MainActor () -> [String]
    private let batch: Int

    init(discovery: any DiscoveryService, batch: Int = 10, interests: @escaping @MainActor () -> [String] = { [] }) {
        self.discovery = discovery
        self.batch = batch
        self.interests = interests
    }

    /// First load, or retry after a failure.
    func start() async {
        guard pages.isEmpty else { return }
        await loadMore()
    }

    /// Loads the next batch when the user nears the end. Pages already shown
    /// this session are never repeated; the server falls back to seed pages
    /// once everything has been seen.
    func loadMoreIfNeeded(current page: PublicPage) async {
        guard let index = pages.firstIndex(of: page), index >= pages.count - 3 else { return }
        await loadMore()
    }

    func refresh() async {
        pages = []
        phase = .loading
        await loadMore()
    }

    private func loadMore() async {
        guard !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        // The fetch runs in its own task so a SwiftUI `.task` that is cancelled
        // when the view re-renders at launch doesn't abort the request and
        // leave the feed showing an error.
        let discovery = discovery, seen = pages.map(\.id), interests = interests(), batch = batch
        let fetch = Task { try await discovery.feed(seen: seen, interests: interests, limit: batch) }
        do {
            let next = try await fetch.value
            let known = Set(pages.map(\.id))
            pages += next.filter { !known.contains($0.id) }
            phase = .ready
        } catch SupabaseError.offline {
            if pages.isEmpty { phase = .failed(offline: true) }
        } catch {
            if pages.isEmpty { phase = .failed(offline: false) }
        }
    }
}
