import Foundation
import Observation

/// Discover's list: what the search, filters and sort ask for, the pages found
/// so far, and the loading and offline states. The grid and the large view
/// share one model, so swiping there moves through the same results.
@MainActor
@Observable
final class BrowseModel {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(offline: Bool)
    }

    var text = ""
    var sort: BrowseSort = .popular
    /// Pages with at least one card in this language; nil shows all.
    var language: CardLanguage?
    var layout: PageLayout?
    /// The "Owned" filter: only pages with a card the viewer owns, the most complete first.
    private(set) var ownedOnly = false
    private(set) var pages: [PublicPage] = []
    private(set) var phase: Phase = .loading

    private let discovery: any DiscoveryService
    private let interests: @MainActor () -> [String]
    /// Catalog IDs of the cards the viewer owns.
    private let owned: @MainActor () -> Set<String>
    /// The cards the Owned filter goes by, taken when the list starts, so marking one
    /// owned can't reorder it halfway down.
    private var ownedIDs: [String] = []
    private var sortBeforeOwned = BrowseSort.popular
    private let batch: Int
    /// What `pages` answers; nil until a load succeeds.
    private var shown: BrowseRequest?
    private var loading: BrowseRequest?
    /// The newest load. An older one that answers late is dropped.
    private var latest = 0
    private var lastSpecies = ""
    private var offset = 0
    private var reachedEnd = false

    init(
        discovery: any DiscoveryService, batch: Int = 20,
        owned: @escaping @MainActor () -> Set<String> = { [] },
        interests: @escaping @MainActor () -> [String] = { [] }
    ) {
        self.discovery = discovery
        self.batch = batch
        self.owned = owned
        self.interests = interests
    }

    var query: DiscoverQuery { DiscoverQuery(text) }

    var request: BrowseRequest {
        BrowseRequest(sort: sort, species: query.species, language: language, layout: layout, ownedOnly: ownedOnly,
                      limit: batch)
    }

    var hasFilters: Bool { language != nil || layout != nil }
    /// The Owned filter has nothing to look for.
    var ownsNothing: Bool { ownedOnly && owned().isEmpty }

    func clearFilters() {
        language = nil
        layout = nil
    }

    /// Turning it on sorts by Most owned; off goes back to the sort before it,
    /// unless another was picked meanwhile.
    func setOwnedOnly(_ isOn: Bool) {
        guard isOn != ownedOnly else { return }
        ownedOnly = isOn
        if isOn {
            sortBeforeOwned = sort
            sort = .owned
        } else if sort == .owned {
            sort = sortBeforeOwned
        }
    }

    /// Loads what is asked for now. Does nothing when it is already showing,
    /// so coming back to Discover keeps the pages and the place in them.
    func run(debounce: Duration = .milliseconds(300)) async {
        // An empty Owned list looks again: cards may have been marked owned since.
        let looksAgain = ownedOnly && pages.isEmpty
        guard request != shown || looksAgain, request != loading else { return }
        if request.species != lastSpecies {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
        }
        lastSpecies = request.species
        shown = nil
        pages = []
        phase = .loading
        await load(from: 0)
    }

    /// Starts the list over. The pages stay until the new ones arrive.
    func refresh() async {
        if pages.isEmpty { phase = .loading }
        await load(from: 0)
    }

    func loadMoreIfNeeded(current page: PublicPage) async {
        guard let index = pages.firstIndex(of: page), index >= pages.count - 4,
              shown == request, loading == nil, !reachedEnd else { return }
        await load(from: offset)
    }

    /// Thumbnails for the next two pages, to prefetch while this one is on screen.
    func upcomingThumbnails(after page: PublicPage) -> [URL] {
        guard let index = pages.firstIndex(of: page) else { return [] }
        return pages.dropFirst(index + 1).prefix(2).flatMap { $0.grid.cards.compactMap(\.thumbnailURL) }
    }

    private func load(from start: Int) async {
        latest += 1
        let turn = latest, asked = request
        loading = asked
        var next = asked
        next.offset = start
        // The fetch runs in its own task so a SwiftUI `.task` that is cancelled
        // when the view re-renders at launch doesn't abort the request and
        // leave Discover showing an error.
        let discovery = discovery, interests = interests()
        if start == 0 { ownedIDs = asked.ownedOnly ? owned().sorted() : [] }
        let ownedIDs = ownedIDs
        let fetch = Task { [next] in
            if next.ownedOnly, ownedIDs.isEmpty { return [PublicPage]() }
            return try await discovery.browse(next, interests: interests, owned: ownedIDs)
        }
        let result = await fetch.result
        guard turn == latest else { return }
        loading = nil
        switch result {
        case .success(let found):
            if start == 0 { pages = [] }
            let before = pages.count, known = Set(pages.map(\.id))
            pages += found.filter { !known.contains($0.id) }
            offset = start + found.count
            reachedEnd = found.count < batch
            shown = asked
            phase = .ready
            // The order moved and this batch was all repeats: nothing new appears
            // on screen to ask for the next one, so go on.
            if start > 0, pages.count == before, !reachedEnd { await load(from: offset) }
        case .failure(let error):
            // A failed refresh or next batch leaves the pages already there.
            if pages.isEmpty { phase = .failed(offline: error as? SupabaseError == .offline) }
        }
    }
}
