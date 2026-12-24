import Foundation
import Observation

/// A creator's public pages, newest first, loaded as you scroll.
@MainActor
@Observable
final class CreatorPagesModel {
    private(set) var list = PageBatches()
    private let discovery: any DiscoveryService
    private let creator: UUID
    private let batch: Int
    private var isLoading = false

    init(discovery: any DiscoveryService, creator: UUID, batch: Int = 30) {
        self.discovery = discovery
        self.creator = creator
        self.batch = batch
    }

    /// The first batch. Does nothing once pages are showing, so coming back
    /// from one keeps your place.
    func start() async throws {
        guard list.pages.isEmpty else { return }
        try await load()
    }

    /// A failed batch leaves the pages already there; scrolling asks again.
    func loadMoreIfNeeded(current page: PublicPage) async {
        guard list.needsMore(at: page) else { return }
        try? await load()
    }

    private func load() async throws {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        // Its own task, so scrolling the cell away doesn't cancel the request.
        let discovery = discovery, creator = creator, batch = batch, list = list
        self.list = try await Task {
            try await list.loadingMore(limit: batch) {
                try await discovery.pages(byCreator: creator, limit: batch, offset: $0)
            }
        }.value
    }
}
