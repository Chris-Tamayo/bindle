import Foundation

/// Collection tab search (owner, 2026-12-10: "can we search cards by binder
/// too"): a binder matches its own title or any card on its pages, the same
/// rule as the Pages view. Pure rules for tests.
enum BinderSearch {
    struct Match: Equatable {
        /// Matching card names, each once, in page order.
        let cardNames: [String]

        /// "Charizard, Charizard ex" or "Charizard and 3 more"; nil for a title-only match.
        var summary: String? {
            guard let first = cardNames.first else { return nil }
            if cardNames.count <= 2 { return cardNames.joined(separator: ", ") }
            return "\(first) and \(cardNames.count - 1) more"
        }
    }

    /// Nil when the binder doesn't match. An empty search matches everything.
    static func match(_ text: String, title: String, cards: [CardRef]) -> Match? {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return Match(cardNames: []) }
        var seen = Set<String>()
        let names = cards.compactMap { card -> String? in
            guard SearchNormalizer.matches(query, in: card.name), seen.insert(card.name).inserted else { return nil }
            return card.name
        }
        if !names.isEmpty { return Match(cardNames: names) }
        return SearchNormalizer.matches(query, in: title) ? Match(cardNames: []) : nil
    }
}
