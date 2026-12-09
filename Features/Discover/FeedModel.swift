import Foundation
import Observation

/// The shuffle feed's session state: pages shown so far, paging, and the
/// loading / offline states (PRD: Shuffle feed, Q28, Q29).
@MainActor
@Observable
final class FeedModel {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(offline: Bool)
    }

    private(set) var pages: [PublicPage] = []
    private(set) var phase: Phase = .loading
    private var isFetching = false
    private let discovery: any DiscoveryService
    private let interests: () -> [String]
    private let batch: Int

    init(discovery: any DiscoveryService, batch: Int = 10, interests: @escaping () -> [String] = { [] }) {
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
        do {
            let next = try await discovery.feed(seen: pages.map(\.id), interests: interests(), limit: batch)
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
