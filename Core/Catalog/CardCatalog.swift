import Foundation

struct CardSearchRequest: Equatable, Hashable, Sendable {
    var query: String = ""
    var language: CardLanguage? = .en
    var setID: String?
    var limit: Int = 30
    var offset: Int = 0
}

struct CardSetSummary: Identifiable, Hashable, Sendable, Decodable {
    let id: String
    let name: String
    let language: CardLanguage
    var releaseDate: String?
    var totalCards: Int?
    /// The size printed on the cards ("4/102"), without secret rares.
    var officialCards: Int?
    /// The set's picture from the official site, copied to our storage: the
    /// pokemon.com logo (English) or the pokemon-card.com booster pack (Japanese).
    var officialImage: String?
    /// TCGdex set logo and symbol, without extension. English sets only.
    var logoBase: String?
    var symbolBase: String?
    /// Image base of the set's cover card (its most valuable card, else its first).
    var coverImageBase: String?

    var officialImageURL: URL? {
        guard let officialImage, officialImage.hasPrefix("https://") else { return nil }
        return URL(string: officialImage)
    }
    var logoURL: URL? { Self.assetURL(logoBase) }
    var symbolURL: URL? { Self.assetURL(symbolBase) }
    var coverThumbnailURL: URL? { CardRef.imageURL(base: coverImageBase, quality: "low") }

    /// "207 cards · 2023"
    var detail: String {
        [totalCards.map { "\($0) cards" }, releaseDate.map { String($0.prefix(4)) }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private static func assetURL(_ base: String?) -> URL? {
        guard let base, !base.isEmpty else { return nil }
        return URL(string: "\(base).png")
    }
}

enum CardCatalogError: Error, Equatable {
    /// No connection. The UI shows an offline state with retry (PRD Q28).
    case offline
    /// The server didn't answer, though the phone has a connection.
    case unreachable
    /// The server answered with an error status.
    case server(status: Int)
    /// The response could not be decoded.
    case invalidResponse
}

/// Card search. The backend catalog (ingested from TCGdex) when configured,
/// bundled fixtures otherwise and in UI tests.
protocol CardCatalog: Sendable {
    func search(_ request: CardSearchRequest) async throws -> [CardRef]
    func sets(language: CardLanguage?) async throws -> [CardSetSummary]
    /// Every card of a set in set order, for master sets (PRD: Master sets).
    func cards(inSet set: CardSetSummary) async throws -> [CardRef]
    /// Who drew the card, or nil when the catalog doesn't know. Looked up for
    /// card detail only, so it also works for cards saved in a page.
    func artist(of card: CardRef) async throws -> String?
}

extension CardCatalog {
    func artist(of card: CardRef) async throws -> String? { nil }

    func cards(inSet set: CardSetSummary) async throws -> [CardRef] {
        CardRef.inSetOrder(try await search(CardSearchRequest(query: "", language: set.language, setID: set.id, limit: 1000)))
    }

    /// The set a card was printed in, or nil when the catalog doesn't list it.
    func set(of card: CardRef) async throws -> CardSetSummary? {
        try await sets(language: card.language).first { $0.name == card.setName && $0.language == card.language }
    }
}

extension CardRef {
    /// Set order: plain numbers numerically, then subsets like TG01 by text.
    static func setOrder(_ lhs: CardRef, _ rhs: CardRef) -> Bool {
        switch (Int(lhs.number), Int(rhs.number)) {
        case let (left?, right?): left == right ? lhs.id < rhs.id : left < right
        case (.some, nil): true
        case (nil, .some): false
        case (nil, nil): lhs.number.localizedStandardCompare(rhs.number) == .orderedAscending
        }
    }

    /// True when different cards have the same plain number, as when a set
    /// holds several decks. "Pikachu (Mirror Holofoil)" is still Pikachu.
    static func shareNumbers(_ cards: [CardRef]) -> Bool {
        var names: [Int: String] = [:]
        return cards.contains { card in
            guard let number = Int(card.number) else { return false }
            let name = String(card.name.prefix { $0 != "(" }).trimmingCharacters(in: .whitespaces)
            defer { names[number] = name }
            return names[number].map { $0 != name } ?? false
        }
    }

    /// Cards in set order. Cards `setOrder` can't tell apart (printed without
    /// a number, as in vintage Japanese sets) keep the catalog's order, which
    /// `set_cards` gives as Pokémon, then Trainers, then Energy.
    static func inSetOrder(_ cards: [CardRef]) -> [CardRef] {
        cards.enumerated().sorted { lhs, rhs in
            if setOrder(lhs.element, rhs.element) { return true }
            if setOrder(rhs.element, lhs.element) { return false }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }
}

struct FixtureCardCatalog: CardCatalog {
    let cards: [CardRef]

    init(cards: [CardRef]) {
        self.cards = cards
    }

    /// Loads `cards.json` from the bundle. Returns an empty catalog rather
    /// than crashing if the file is missing or malformed.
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

    func search(_ request: CardSearchRequest) async throws -> [CardRef] {
        searchSync(request)
    }

    func searchSync(_ request: CardSearchRequest) -> [CardRef] {
        let matches = cards.filter { card in
            (request.language == nil || card.language == request.language)
                && (request.setID == nil || card.setName == request.setID)
                && (SearchNormalizer.matches(request.query, in: "\(card.name) \(card.setName) \(card.number)")
                    || SearchNormalizer.isFuzzyMatch(request.query, name: card.name))
        }
        return Array(matches.dropFirst(request.offset).prefix(request.limit))
    }

    func sets(language: CardLanguage?) async throws -> [CardSetSummary] {
        var seen = Set<String>()
        return cards
            .filter { language == nil || $0.language == language }
            .compactMap { card in
                guard seen.insert(card.setName).inserted else { return nil }
                return CardSetSummary(
                    id: card.setName, name: card.setName, language: card.language, coverImageBase: card.imageBase
                )
            }
    }
}

extension FixtureCardCatalog {
    /// Bundled fixtures, loaded once.
    static let shared = FixtureCardCatalog()
}

/// Delays every search, so UI tests can see loading states (`-slow-catalog`).
struct SlowCardCatalog: CardCatalog {
    let base: any CardCatalog
    /// Long enough that the loading state outlasts launch and the tab switch.
    var delay: Duration = .seconds(6)

    func search(_ request: CardSearchRequest) async throws -> [CardRef] {
        try await Task.sleep(for: delay)
        return try await base.search(request)
    }

    func sets(language: CardLanguage?) async throws -> [CardSetSummary] {
        try await base.sets(language: language)
    }
}
