import Foundation
import Observation

/// The signed-in user's liked pages, loaded a batch at a time.
@MainActor
@Observable
final class LikedPagesModel {
    /// Nil until the first load finishes.
    private(set) var pages: [PublicPage]?
    private(set) var failed = false

    private let social: any SocialService
    private let batch: Int
    /// Every liked page, newest like first; some may no longer be public.
    private var ids: [UUID] = []
    /// How many of `ids` have been asked for.
    private var asked = 0
    private var isLoadingMore = false
    /// Goes up with each `load`, so a slower, older answer is dropped.
    private var generation = 0

    init(social: any SocialService, batch: Int = 40) {
        self.social = social
        self.batch = batch
    }

    /// Starts over from the newest like, keeping as many pages as were showing.
    func load() async {
        generation += 1
        let current = generation
        do {
            let ids = try await social.likedPageIDs()
            let (found, end) = try await fetch(ids, from: 0, atLeast: max(asked, batch))
            guard current == generation else { return }
            self.ids = ids
            asked = end
            pages = found
            failed = false
        } catch {
            if current == generation, pages == nil { failed = true }
        }
    }

    func loadMore() async {
        guard !isLoadingMore, let shown = pages, asked < ids.count else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let current = generation
        // A failure leaves `asked` where it was, so scrolling back tries again.
        guard let (found, end) = try? await fetch(ids, from: asked, atLeast: batch), current == generation else { return }
        asked = end
        pages = shown + found
    }

    /// Reads batches from `start` until `count` likes are covered and at least
    /// one page is found: likes of pages that went private come back empty, and
    /// a batch of only those must not end the list early.
    private func fetch(_ ids: [UUID], from start: Int, atLeast count: Int) async throws -> ([PublicPage], Int) {
        var found: [PublicPage] = []
        var next = start
        while next < ids.count, next < start + count || found.isEmpty {
            let end = min(next + batch, ids.count)
            found += try await social.publicPages(Array(ids[next..<end]))
            next = end
        }
        return (found, next)
    }
}
