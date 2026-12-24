import Foundation

/// What a page's cards share, for "Recommended for this page" (PRD v1.4 J),
/// rule-based. The page's themes are its evolution families, its Pokémon and
/// its sets; the theme most of the page shares comes first, and at a tie
/// family beats Pokémon beats set. Every suggestion says why.
enum PageThemes {
    enum Theme: Hashable {
        /// Members of the family not on the page yet, in evolution order.
        case family(name: String, missing: [String])
        case pokemon(String)
        case set(String)

        fileprivate var priority: Int {
            switch self {
            case .family: 0
            case .pokemon: 1
            case .set: 2
            }
        }

        var reason: String {
            switch self {
            case .family(let name, _): "Same family · \(name)"
            case .pokemon(let name): "Same Pokémon · \(name)"
            case .set(let name): "Same set · \(name)"
            }
        }
    }

    /// The page's themes, strongest first; at a full tie, the earlier card's.
    static func themes(on cards: [CardRef]) -> [Theme] {
        let names = cards.map(Recommendations.pokemonName(of:))
        let present = Set(names)
        var counts: [Theme: Int] = [:]
        var firstSeen: [Theme: Int] = [:]
        func count(_ theme: Theme, at position: Int) {
            counts[theme, default: 0] += 1
            if firstSeen[theme] == nil { firstSeen[theme] = position }
        }
        for (position, card) in cards.enumerated() {
            let name = names[position]
            if let family = PokemonFamilies.family(of: name), let root = family.first {
                let missing = family.filter { !present.contains($0) }
                if !missing.isEmpty { count(.family(name: root, missing: missing), at: position) }
            }
            count(.pokemon(name), at: position)
            count(.set(card.setName), at: position)
        }
        return counts.keys.sorted {
            let left = (-(counts[$0] ?? 0), $0.priority, firstSeen[$0] ?? 0)
            let right = (-(counts[$1] ?? 0), $1.priority, firstSeen[$1] ?? 0)
            return left < right
        }
    }

    /// Turns catalog results per theme into suggestions, without anything in
    /// `excluding` and without repeats. A family leads with one card of each
    /// missing member, so a page of Eeveelutions is offered the other
    /// Eeveelutions before a second Vaporeon. A Pokémon or set leads with up to
    /// a third of the places, so one with many printings (Pikachu) doesn't take
    /// them all. What's left fills up in the same order.
    static func suggestions(
        themes: [Theme],
        results: [Theme: [CardRef]],
        excluding: Set<String>,
        language: CardLanguage?,
        limit: Int = 6
    ) -> [Recommendations.Suggestion] {
        var leads: [[Recommendations.Suggestion]] = [], rest: [[Recommendations.Suggestion]] = []
        for theme in themes {
            var cards = (results[theme] ?? []).filter {
                (language == nil || $0.language == language) && !excluding.contains($0.id)
            }
            var lead = max(1, limit / 3)
            switch theme {
            case .family(_, let missing):
                cards = cards.filter { missing.contains(Recommendations.pokemonName(of: $0)) }
                cards = roundRobin(cards, by: missing)
                lead = Set(cards.map(Recommendations.pokemonName(of:))).count
            case .pokemon(let name):
                cards = cards.filter { Recommendations.pokemonName(of: $0) == name }
            case .set(let name):
                cards = cards.filter { $0.setName == name }
            }
            let found = cards.map { Recommendations.Suggestion(card: $0, reason: theme.reason) }
            leads.append(Array(found.prefix(lead)))
            rest.append(Array(found.dropFirst(lead)))
        }
        return Recommendations.rank(leads + rest, excluding: excluding, limit: limit)
    }

    /// The language most of the page is in, so suggestions match it.
    static func language(of cards: [CardRef]) -> CardLanguage? {
        let counts = Dictionary(grouping: cards, by: \.language).mapValues(\.count)
        return counts.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key
    }

    /// Catalog searches for one theme.
    static func queries(for theme: Theme) -> [String] {
        switch theme {
        case .family(_, let missing): missing
        case .pokemon(let name): [name]
        case .set(let name): [name]
        }
    }

    private static func roundRobin(_ cards: [CardRef], by order: [String]) -> [CardRef] {
        var buckets = order.map { name in cards.filter { Recommendations.pokemonName(of: $0) == name } }
        var result: [CardRef] = []
        while buckets.contains(where: { !$0.isEmpty }) {
            for index in buckets.indices where !buckets[index].isEmpty {
                result.append(buckets[index].removeFirst())
            }
        }
        return result
    }
}
