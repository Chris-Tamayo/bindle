import Foundation

/// A collector's own master set (PRD v1.4 B, Pro): every card of one Pokémon,
/// or of its evolution family, in one language, optionally within a run of
/// sets. The catalog supplies the cards, oldest set first; the collector can
/// leave any out before the binder is made.
struct CustomMasterSet: Equatable, Sendable {
    /// The Pokémon as typed: "Pikachu", or "ピカチュウ" for Japanese cards.
    var pokemon = ""
    /// Also collect the rest of its evolution family (English names only).
    var includesFamily = false
    var language: CardLanguage = .en
    /// First and last set of the run, in release order. Nil is open-ended.
    var firstSet: CardSetSummary?
    var lastSet: CardSetSummary?

    /// What a custom set counts, under its progress.
    static let summary = "Custom: one of each card you picked. Every printing of a card counts."

    /// Stored on the binder in place of a set ID.
    static let binderSetID = "custom"
    /// Searches are paged; this stops a runaway query.
    private static let pageSize = 100
    private static let maxPages = 20

    private var trimmedName: String { pokemon.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The family the typed Pokémon belongs to, when the table knows it.
    var family: [String]? {
        guard language == .en else { return nil }
        return PokemonFamilies.all.first { family in
            family.contains { $0.compare(trimmedName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        }
    }

    /// The typed name, spelled as the family table spells it.
    private var displayName: String {
        family?.first { $0.compare(trimmedName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            ?? trimmedName
    }

    /// The Pokémon whose cards the set collects.
    var species: [String] {
        guard !trimmedName.isEmpty else { return [] }
        if includesFamily, let family { return family }
        return [displayName]
    }

    /// "Every Pikachu" or "Eevee family", plus "(JP)" for Japanese cards.
    var title: String {
        let base = includesFamily && family != nil ? "\(displayName) family" : "Every \(displayName)"
        return language == .ja ? "\(base) (JP)" : base
    }

    /// True when a card's printed name is one of `species`: as a whole word in
    /// English ("Ash's Pikachu", "Pikachu ex", not "Mewtwo" for Mew), anywhere
    /// in the name in Japanese, which has no spaces ("ピカチュウex").
    static func matches(_ cardName: String, species: [String], language: CardLanguage) -> Bool {
        species.contains { name in
            var searchRange = cardName.startIndex..<cardName.endIndex
            while let found = cardName.range(of: name, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
                if language == .ja || isWord(found, in: cardName) { return true }
                searchRange = found.upperBound..<cardName.endIndex
            }
            return false
        }
    }

    private static func isWord(_ range: Range<String.Index>, in text: String) -> Bool {
        let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
        let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
        return [before, after].allSatisfy { $0.map { !$0.isLetter && !$0.isNumber } ?? true }
    }

    /// Sets oldest first; sets without a release date keep the catalog's order, after the dated ones.
    static func releaseOrder(_ sets: [CardSetSummary]) -> [CardSetSummary] {
        sets.enumerated().sorted { lhs, rhs in
            switch (lhs.element.releaseDate, rhs.element.releaseDate) {
            case let (left?, right?) where left != right: left < right
            case (.some, nil): true
            case (nil, .some): false
            default: lhs.offset < rhs.offset
            }
        }.map(\.element)
    }

    /// The matching cards within the run of sets, oldest set first and in
    /// set order within each set, each once and with no particular printing.
    func arrange(_ found: [CardRef], sets: [CardSetSummary]) -> [CardRef] {
        let order = Self.releaseOrder(sets.filter { $0.language == language })
        let rank = Dictionary(order.enumerated().map { ($0.element.name, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let low = firstSet.flatMap { rank[$0.name] } ?? Int.min
        let high = lastSet.flatMap { rank[$0.name] } ?? Int.max
        let isRanged = firstSet != nil || lastSet != nil
        var seen = Set<String>()
        let kept = found.filter { card in
            guard card.language == language, Self.matches(card.name, species: species, language: language),
                  seen.insert(card.id).inserted else { return false }
            guard isRanged else { return true }
            guard let setRank = rank[card.setName] else { return false }
            return min(low, high) <= setRank && setRank <= max(low, high)
        }
        let bySet = Dictionary(grouping: kept, by: \.setName)
        let setNames = bySet.keys.sorted { (rank[$0] ?? Int.max, $0) < (rank[$1] ?? Int.max, $1) }
        return setNames.flatMap { CardRef.inSetOrder(bySet[$0] ?? []) }.map(\.anyPrinting)
    }

    /// Every card of these Pokémon, arranged within the run of sets.
    func cards(from catalog: any CardCatalog, sets: [CardSetSummary]) async throws -> [CardRef] {
        arrange(try await Self.search(species, language: language, in: catalog), sets: sets)
    }

    /// Searches the catalog for each Pokémon, page by page. The search forgives
    /// typos, so the results hold other cards too: check them with `matches`.
    static func search(_ species: [String], language: CardLanguage, in catalog: any CardCatalog) async throws -> [CardRef] {
        var found: [CardRef] = []
        for name in species {
            for page in 0..<maxPages {
                let request = CardSearchRequest(
                    query: name, language: language, limit: pageSize, offset: page * pageSize
                )
                let results = try await catalog.search(request)
                found += results
                if results.count < pageSize { break }
            }
        }
        return found
    }
}

extension CardRef {
    /// The card with no printing chosen and no printing list: one pocket per card.
    var anyPrinting: CardRef {
        var card = self
        card.variant = nil
        card.variants = nil
        card.nameJa = nil
        return card
    }
}
