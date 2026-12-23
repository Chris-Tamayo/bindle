import SwiftUI

/// "Recommended for this page" inside the picker (PRD v1.4 I, rules from J):
/// same Pokémon first, then same set. Each suggestion says why. Tapping
/// one adds it to the selection, never straight to the page.
enum Recommendations {
    struct Suggestion: Identifiable, Equatable, Sendable {
        let card: CardRef
        let reason: String
        var id: String { card.id }
    }

    /// Printing suffixes dropped to find the Pokémon: "Charizard ex" -> "Charizard".
    private static let suffixes = [
        " VMAX", " VSTAR", " V", " GX", "-GX", " EX", "-EX", " ex", " BREAK", " LV.X", " Prime", " Star", " δ", " ★", " ☆", " ◇",
    ]

    /// "Charizard" for "Charizard ex", "M Charizard EX", "Charizard ☆ δ" and
    /// "Charizard (Box Topper)", as the catalog spells them in both languages.
    static func pokemonName(of card: CardRef) -> String {
        var name = card.name
        if let note = name.range(of: " ("), name.hasSuffix(")") { name = String(name[..<note.lowerBound]) }
        while let suffix = suffixes.first(where: { name.hasSuffix($0) }) {
            name = String(name.dropLast(suffix.count))
        }
        if name.hasPrefix("M ") { name = String(name.dropFirst(2)) }
        return name.trimmingCharacters(in: .whitespaces)
    }

    /// The newest seeds matter most: the last cards picked, then the page.
    static func seeds(selected: [CardRef], onPage: [CardRef], limit: Int = 2) -> [CardRef] {
        var seen = Set<String>()
        return (selected.reversed() + onPage).filter { seen.insert(pokemonName(of: $0) + "|" + $0.setName).inserted }
            .prefix(limit).map { $0 }
    }

    /// Merges candidate lists in priority order, without anything already
    /// picked or on the page, and without repeats.
    static func rank(_ groups: [[Suggestion]], excluding: Set<String>, limit: Int = 6) -> [Suggestion] {
        var seen = excluding
        var result: [Suggestion] = []
        for group in groups {
            for suggestion in group where seen.insert(suggestion.card.id).inserted {
                result.append(suggestion)
                if result.count == limit { return result }
            }
        }
        return result
    }

    /// Catalog lookups for one seed: same Pokémon, then same set. The catalog
    /// has no artist, so "same artist" isn't here (decisions.md, 2026-12-23).
    static func candidates(for seed: CardRef, catalog: any CardCatalog) async -> [[Suggestion]] {
        let name = pokemonName(of: seed)
        let sameName = (try? await catalog.search(CardSearchRequest(query: name, language: seed.language, limit: 20))) ?? []
        let sameSet = await setCards(like: seed, catalog: catalog)
        return [
            sameName.filter { pokemonName(of: $0) == name }.map { Suggestion(card: $0, reason: "Same Pokémon · \(name)") },
            sameSet.map { Suggestion(card: $0, reason: "Same set · \(seed.setName)") },
        ]
    }

    /// A set's cards by its name. Looked up as a set, because searching for
    /// "Base Set" or "151" by text mostly finds other sets.
    static func cards(inSet name: String, language: CardLanguage?, catalog: any CardCatalog) async -> [CardRef] {
        guard let sets = try? await catalog.sets(language: language),
              let set = sets.first(where: { $0.name == name }) else { return [] }
        return (try? await catalog.cards(inSet: set)) ?? []
    }

    /// The seed's set, cards of its rarity first, so an illustration rare
    /// brings up the set's other illustration rares.
    private static func setCards(like seed: CardRef, catalog: any CardCatalog) async -> [CardRef] {
        let cards = await cards(inSet: seed.setName, language: seed.language, catalog: catalog)
        guard let rarity = seed.rarity else { return cards }
        return cards.filter { $0.rarity == rarity } + cards.filter { $0.rarity != rarity }
    }

    /// Keeps a third of the places for the same set, so a Pokémon with many
    /// printings (Pikachu) doesn't take them all. Every third card is from the
    /// set, so both show without scrolling. Unused places go back.
    static func mix(samePokemon: [Suggestion], sameSet: [Suggestion], excluding: Set<String>, limit: Int) -> [Suggestion] {
        let pokemon = rank([samePokemon], excluding: excluding, limit: limit)
        let taken = excluding.union(pokemon.map(\.id))
        let set = rank([sameSet], excluding: taken, limit: limit)
        var kept = pokemon.prefix(max(limit - limit / 3, limit - set.count))
        var fromSet = set.prefix(limit - kept.count)
        var result: [Suggestion] = []
        while !kept.isEmpty || !fromSet.isEmpty {
            result += kept.prefix(2)
            kept = kept.dropFirst(2)
            result += fromSet.prefix(1)
            fromSet = fromSet.dropFirst()
        }
        return result
    }
}

extension Recommendations {
    /// Same-Pokémon cards for every seed, then same-set cards, without the
    /// ones in `excluding`. None when there is nothing to base them on.
    static func load(selected: [CardRef], onPage: [CardRef], excluding: Set<String>,
                     catalog: any CardCatalog, limit: Int = 6) async -> [Suggestion] {
        let seeds = seeds(selected: selected, onPage: onPage)
        guard !seeds.isEmpty else { return [] }
        var samePokemon: [Suggestion] = [], sameSet: [Suggestion] = []
        for seed in seeds {
            let found = await candidates(for: seed, catalog: catalog)
            samePokemon += found[0]
            sameSet += found[1]
        }
        return mix(samePokemon: samePokemon, sameSet: sameSet, excluding: excluding, limit: limit)
    }
}

/// A horizontal strip of suggestions above the picker's bottom bar. Hidden
/// when there is nothing to base suggestions on, never random cards.
struct RecommendedStrip: View {
    let suggestions: [Recommendations.Suggestion]
    let number: (CardRef) -> Int?
    let toggle: (CardRef) -> Void

    var body: some View {
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text("Recommended for this page")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, BindleSpacing.md)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: BindleSpacing.sm) {
                        ForEach(suggestions) { suggestion in
                            cell(suggestion)
                        }
                    }
                    .padding(.horizontal, BindleSpacing.md)
                }
            }
            .padding(.vertical, BindleSpacing.xs)
            // Same cap as the picker's bottom bar: at accessibility sizes the
            // strip took half the sheet and cut every reason to "Sa…". The
            // full card name and reason stay in the VoiceOver label.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .background(.regularMaterial)
            .accessibilityIdentifier("picker.recommended")
        }
    }

    private func cell(_ suggestion: Recommendations.Suggestion) -> some View {
        let picked = number(suggestion.card)
        return Button { toggle(suggestion.card) } label: {
            VStack(alignment: .leading, spacing: 2) {
                CardThumbnail(card: suggestion.card)
                    .frame(width: 64)
                    .overlay(alignment: .topTrailing) {
                        if let picked {
                            Text("\(picked)")
                                .font(.inter(.caption2, .bold).monospacedDigit())
                                .foregroundStyle(BindleColor.background)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(BindleColor.ink))
                                .overlay(Circle().strokeBorder(BindleColor.background, lineWidth: 2))
                                .padding(3)
                        }
                    }
                Text(suggestion.reason)
                    .font(.inter(.caption2))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .lineLimit(2)
                    .frame(width: 72, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(suggestion.card.name), \(suggestion.reason)")
        .accessibilityValue(picked.map { "Selected, \($0)" } ?? "")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("recommended.\(suggestion.card.providerId)")
    }
}
