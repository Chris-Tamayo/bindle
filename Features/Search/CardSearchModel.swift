import Foundation
import Observation

/// Debounced, cancellable card search shared by the card picker and the
/// Search tab. Holds the loading / results / empty / offline states.
@MainActor
@Observable
final class CardSearchModel {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded([CardRef])
        case failed(CardCatalogError)
    }

    var query = "" {
        didSet {
            // A Japanese name is only on Japanese cards.
            if query != oldValue, scope == nil, language == .en, ScanText.hasJapanese(query) { setLanguage(.ja) }
        }
    }
    var language: CardLanguage? = .en
    var selectedSet: CardSetSummary?
    /// Only finds cards of this set, for a master set's card bank.
    let scope: BinderDashboard.SetScope?
    private(set) var phase: Phase = .idle

    /// The current results, or none while loading or failed.
    var loadedCards: [CardRef] {
        if case .loaded(let cards) = phase { cards } else { [] }
    }
    private(set) var sets: [CardSetSummary] = []

    /// Every card of a custom set's Pokémon, once loaded.
    private var customCards: [CardRef]?
    private let catalog: any CardCatalog
    private let debounce: Duration

    /// Starts on English cards; typing a Japanese name switches to Japanese.
    init(
        catalog: any CardCatalog,
        debounce: Duration = .milliseconds(250),
        language: CardLanguage? = .en,
        scope: BinderDashboard.SetScope? = nil
    ) {
        self.catalog = catalog
        self.debounce = debounce
        self.language = scope?.language ?? language
        self.scope = scope
    }

    var request: CardSearchRequest {
        CardSearchRequest(query: query, language: language, setID: selectedSet?.id)
    }

    /// Nothing typed and no set picked: the Search tab shows its hint, not cards.
    var isBlank: Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedSet == nil && scope == nil
    }

    var hasActiveFilters: Bool {
        !query.isEmpty || (scope == nil && (language != nil || selectedSet != nil))
    }

    /// Plain-language description of the active filters for empty states (PRD Q29).
    var filterDescription: String {
        var parts: [String] = []
        if let language { parts.append("\(language.shortLabel) cards") }
        if let selectedSet { parts.append("in \(selectedSet.name)") }
        return parts.joined(separator: " ")
    }

    /// A master set's bank has no filters to clear, only what's typed.
    var clearTitle: String { scope == nil ? "Clear filters" : "Clear search" }

    func clearFilters() {
        query = ""
        guard scope == nil else { return }
        language = nil
        selectedSet = nil
    }

    func setLanguage(_ newValue: CardLanguage?) {
        guard newValue != language else { return }
        language = newValue
        if let selectedSet, let newValue, selectedSet.language != newValue {
            self.selectedSet = nil
        }
    }

    /// Runs the current request after the debounce. Call from `.task(id: request)`
    /// so SwiftUI cancels the previous search when the input changes.
    func run(debounced: Bool = true) async {
        let request = self.request
        if debounced, !request.query.isEmpty {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
        }
        if case .loaded = phase {} else { phase = .loading }
        do {
            let results = try await self.results(for: request)
            guard !Task.isCancelled, request == self.request else { return }
            phase = .loaded(results)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(error as? CardCatalogError ?? .unreachable)
        }
    }

    private func results(for request: CardSearchRequest) async throws -> [CardRef] {
        guard let scope else {
            // A set with nothing typed shows every card, not the first page of a search.
            if request.query.trimmingCharacters(in: .whitespaces).isEmpty, let selectedSet {
                return try await catalog.cards(inSet: selectedSet)
            }
            return try await catalog.search(request)
        }
        if let species = scope.species { return try await customSet(species, in: scope, matching: request.query) }
        // Nothing typed: the whole set, in its order.
        if request.query.trimmingCharacters(in: .whitespaces).isEmpty, let selectedSet {
            return try await catalog.cards(inSet: selectedSet).filter(scope.contains)
        }
        var request = request
        request.limit = 100
        return try await catalog.search(request).filter(scope.contains)
    }

    /// A custom set isn't one of the catalog's, so its Pokémon's cards are
    /// loaded once and searched here. Asking the catalog for "Pikachu Snorlax"
    /// would find every Pikachu, since it forgives words that don't match.
    private func customSet(_ species: [String], in scope: BinderDashboard.SetScope, matching query: String) async throws -> [CardRef] {
        let cards: [CardRef]
        if let customCards {
            cards = customCards
        } else {
            var seen = Set<String>()
            cards = try await CustomMasterSet.search(species, language: scope.language, in: catalog)
                .filter { scope.contains($0) && seen.insert($0.id).inserted }
            customCards = cards
        }
        let exact = cards.filter {
            SearchNormalizer.matches(query, in: "\($0.name) \($0.nameJa ?? "") \($0.setName) \($0.number)")
        }
        return exact.isEmpty ? cards.filter { SearchNormalizer.isFuzzyMatch(query, name: $0.name) } : exact
    }

    /// Finds the scope's set in the catalog, so its cards show before anything is typed.
    func loadScope() async {
        guard let scope, scope.species == nil, let name = scope.name else { return }
        selectedSet = (try? await catalog.sets(language: scope.language))?.first { $0.name == name }
    }

    func loadSets() async {
        sets = (try? await catalog.sets(language: language)) ?? []
    }
}
