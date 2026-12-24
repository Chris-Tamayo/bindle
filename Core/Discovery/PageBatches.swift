import Foundation

/// A list of public pages that loads a batch at a time, with no limit on how far it goes.
struct PageBatches: Equatable, Sendable {
    private(set) var pages: [PublicPage] = []
    /// Where the next batch starts.
    private(set) var offset = 0
    private(set) var reachedEnd = false

    /// Adds a batch asked for with `limit`. Pages already listed are left out:
    /// they come back when the order moves while scrolling.
    mutating func add(_ found: [PublicPage], limit: Int) {
        let known = Set(pages.map(\.id))
        pages += found.filter { !known.contains($0.id) }
        offset += found.count
        reachedEnd = found.count < limit
    }

    /// Whether `page` is close enough to the end to load the next batch.
    func needsMore(at page: PublicPage) -> Bool {
        !reachedEnd && pages.suffix(4).contains { $0.id == page.id }
    }

    /// Loads batches until one adds a page or the list ends: a batch of only
    /// repeats puts nothing new on screen to ask for the next one.
    func loadingMore(limit: Int, _ fetch: (Int) async throws -> [PublicPage]) async rethrows -> PageBatches {
        var next = self
        repeat {
            next.add(try await fetch(next.offset), limit: limit)
        } while next.pages.count == pages.count && !next.reachedEnd
        return next
    }
}
