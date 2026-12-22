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
            return
        }
        if case .species = request.match {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
        }
        phase = .loading
        do {
            let pages = try await discovery.pages(request)
            guard !Task.isCancelled, request == self.request else { return }
            phase = .loaded(pages)
        } catch SupabaseError.offline {
            phase = .failed(offline: true)
        } catch {
            phase = .failed(offline: false)
        }
    }
}
