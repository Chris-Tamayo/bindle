import Foundation

/// Remembers recent catalog answers for a few minutes, so going back to a
/// search, retyping a query or reopening the set picker shows results at once
/// instead of asking the server again. Failures are never cached.
actor CachingCardCatalog: CardCatalog {
    private struct Entry<Value> {
        let value: Value
        let storedAt: ContinuousClock.Instant
    }

    private let base: any CardCatalog
    private let lifetime: Duration
    private let maxSearches: Int
    private let clock = ContinuousClock()
    private var searches: [CardSearchRequest: Entry<[CardRef]>] = [:]
    private var setLists: [CardLanguage?: Entry<[CardSetSummary]>] = [:]
    private var setCards: [String: Entry<[CardRef]>] = [:]

    init(base: any CardCatalog, lifetime: Duration = .seconds(600), maxSearches: Int = 100) {
        self.base = base
        self.lifetime = lifetime
        self.maxSearches = maxSearches
    }

    func search(_ request: CardSearchRequest) async throws -> [CardRef] {
        if let hit = fresh(searches[request]) { return hit }
        let results = try await base.search(request)
        if searches.count >= maxSearches {
            // Drop the oldest answer; the cache is small, so a scan is fine.
            if let oldest = searches.min(by: { $0.value.storedAt < $1.value.storedAt })?.key {
                searches[oldest] = nil
            }
        }
        searches[request] = Entry(value: results, storedAt: clock.now)
        return results
    }

    func sets(language: CardLanguage?) async throws -> [CardSetSummary] {
        if let hit = fresh(setLists[language]) { return hit }
        let results = try await base.sets(language: language)
        setLists[language] = Entry(value: results, storedAt: clock.now)
        return results
    }

    func cards(inSet set: CardSetSummary) async throws -> [CardRef] {
        if let hit = fresh(setCards[set.id]) { return hit }
        let results = try await base.cards(inSet: set)
        setCards[set.id] = Entry(value: results, storedAt: clock.now)
        return results
    }

    func artist(of card: CardRef) async throws -> String? {
        try await base.artist(of: card)
    }

    private func fresh<Value>(_ entry: Entry<Value>?) -> Value? {
        guard let entry, clock.now - entry.storedAt < lifetime else { return nil }
        return entry.value
    }
}
