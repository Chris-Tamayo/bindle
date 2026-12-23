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
            if query != oldValue, language == .en, ScanText.hasJapanese(query) { setLanguage(.ja) }
        }
    }
    var language: CardLanguage? = .en
    var selectedSet: CardSetSummary?
    private(set) var phase: Phase = .idle

    /// The current results, or none while loading or failed.
    var loadedCards: [CardRef] {
        if case .loaded(let cards) = phase { cards } else { [] }
    }
    private(set) var sets: [CardSetSummary] = []

    private let catalog: any CardCatalog
    private let debounce: Duration

    /// Starts on the language chosen in onboarding (English unless changed).
    init(
        catalog: any CardCatalog,
        debounce: Duration = .milliseconds(250),
        language: CardLanguage? = CollectingPreferences.languageFocus().searchLanguage
    ) {
        self.catalog = catalog
        self.debounce = debounce
        self.language = language
    }

    var request: CardSearchRequest {
        CardSearchRequest(query: query, language: language, setID: selectedSet?.id)
    }

    /// Nothing typed and no set picked: the Search tab shows its hint, not cards.
    var isBlank: Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedSet == nil
    }

    var hasActiveFilters: Bool {
        !query.isEmpty || language != nil || selectedSet != nil
    }

    /// Plain-language description of the active filters for empty states (PRD Q29).
    var filterDescription: String {
        var parts: [String] = []
        if let language { parts.append("\(language.shortLabel) cards") }
        if let selectedSet { parts.append("in \(selectedSet.name)") }
        return parts.joined(separator: " ")
    }

    func clearFilters() {
        query = ""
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
            let results = try await catalog.search(request)
            guard !Task.isCancelled, request == self.request else { return }
            phase = .loaded(results)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(error as? CardCatalogError ?? .offline)
        }
    }

    func loadSets() async {
        sets = (try? await catalog.sets(language: language)) ?? []
    }
}
