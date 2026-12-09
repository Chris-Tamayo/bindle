import Foundation

/// Card search. Phase 1 uses bundled fixtures; Phase 2 replaces this with
/// the Supabase-backed catalog ingested from TCGdex.
protocol CardCatalog: Sendable {
    func search(_ query: String, language: CardLanguage?) -> [CardRef]
}

struct FixtureCardCatalog: CardCatalog {
    let cards: [CardRef]

    init(cards: [CardRef]) {
        self.cards = cards
    }

    /// Loads `Fixtures/cards.json` from the app bundle. Returns an empty
    /// catalog rather than crashing if the file is missing or malformed.
    init(bundle: Bundle = .main) {
        guard
            let url = bundle.url(forResource: "cards", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode([CardRef].self, from: data)
        else {
            self.init(cards: [])
            return
        }
        self.init(cards: decoded)
    }

    func search(_ query: String, language: CardLanguage?) -> [CardRef] {
        cards.filter { card in
            (language == nil || card.language == language)
                && SearchNormalizer.matches(query, in: "\(card.name) \(card.setName) \(card.number)")
        }
    }
}

extension FixtureCardCatalog {
    /// Bundled fixtures, loaded once.
    static let shared = FixtureCardCatalog()
}
