import Foundation
import Observation

/// Search by card: public pages containing a card or species (PRD: Search by card).
@MainActor
@Observable
final class PageSearchModel {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded([PublicPage])
        case failed(offline: Bool)
    }

    var species = ""
    var sort: PageSort = .saves
    /// Pages with at least one card in this language; nil shows all.
    var language: CardLanguage?
    var layout: PageLayout?
    var completeOnly = false
    private(set) var phase: Phase = .idle
    /// When set, searches this exact printing instead of `species`.
    var exactCardID: String?

    private let discovery: any DiscoveryService
    private var list = PageBatches()
    /// What `list` answers; nil until a search succeeds.
    private var shown: PageSearchRequest?
    private var isLoadingMore = false

    init(discovery: any DiscoveryService) {
        self.discovery = discovery
    }

    var request: PageSearchRequest? {
        let match: CardMatch
        if let exactCardID {
            match = .exact(exactCardID)
        } else {
            let name = species.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            match = .species(name)
        }
        return PageSearchRequest(match: match, sort: sort, language: language, layout: layout, completeOnly: completeOnly)
    }

    var hasFilters: Bool { language != nil || layout != nil || completeOnly }

    var filterDescription: String {
        var parts: [String] = []
        if let language { parts.append("\(language.shortLabel) cards") }
        if let layout { parts.append(layout.title) }
        if completeOnly { parts.append("complete pages") }
        return parts.joined(separator: ", ")
    }

    func clearFilters() {
        language = nil
        layout = nil
        completeOnly = false
    }

    func run(debounce: Duration = .milliseconds(300)) async {
        guard let request else {
            phase = .idle
            shown = nil
            return
        }
        // Coming back from a page keeps the results and your place in them.
        guard request != shown else { return }
        if case .species = request.match {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
        }
        phase = .loading
        shown = nil
        do {
            let pages = try await discovery.pages(request)
            guard !Task.isCancelled, request == self.request else { return }
            list = PageBatches()
            list.add(pages, limit: request.limit)
            shown = request
            phase = .loaded(list.pages)
        } catch SupabaseError.offline {
            phase = .failed(offline: true)
        } catch {
            phase = .failed(offline: false)
        }
    }

    /// Loads the next batch when `page` is near the end. A failed batch leaves
    /// the pages already there; scrolling asks again.
    func loadMoreIfNeeded(current page: PublicPage) async {
        guard let request, request == shown, !isLoadingMore, list.needsMore(at: page) else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        // Its own task, so scrolling the cell away doesn't cancel the request.
        let discovery = discovery, list = list
        let more = try? await Task {
            try await list.loadingMore(limit: request.limit) { offset in
                var next = request
                next.offset = offset
                return try await discovery.pages(next)
            }
        }.value
        guard let more, request == shown else { return }
        self.list = more
        phase = .loaded(more.pages)
    }
}
