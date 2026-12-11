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
    private static let suffixes = [" VMAX", " VSTAR", " V", " GX", " EX", " ex", " BREAK", " LV.X", " Prime", " δ", " ★"]

    static func pokemonName(of card: CardRef) -> String {
        var name = card.name
        for suffix in suffixes where name.hasSuffix(suffix) {
            name = String(name.dropLast(suffix.count))
        }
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

    /// Catalog lookups for one seed: same Pokémon, then same set.
    static func candidates(for seed: CardRef, catalog: any CardCatalog) async -> [[Suggestion]] {
        let name = pokemonName(of: seed)
        let sameName = (try? await catalog.search(CardSearchRequest(query: name, language: seed.language, limit: 20))) ?? []
        let sameSet = (try? await catalog.search(CardSearchRequest(query: seed.setName, language: seed.language, limit: 20))) ?? []
        return [
            sameName.filter { pokemonName(of: $0) == name }.map { Suggestion(card: $0, reason: "Same Pokémon · \(name)") },
            sameSet.filter { $0.setName == seed.setName }.map { Suggestion(card: $0, reason: "Same set · \(seed.setName)") },
        ]
    }
}

/// A horizontal strip of suggestions above the picker's bottom bar. Hidden
/// when there is nothing to base suggestions on, never random cards.
struct RecommendedStrip: View {
    let selected: [CardRef]
    let onPage: [CardRef]
    let number: (CardRef) -> Int?
    let toggle: (CardRef) -> Void

    @Environment(\.cardCatalog) private var catalog
    @State private var suggestions: [Recommendations.Suggestion] = []

    var body: some View {
        let seeds = Recommendations.seeds(selected: selected, onPage: onPage)
        // Not a Group: an empty Group never appears, so its task would never run.
        VStack(spacing: 0) {
            Color.clear.frame(height: 0)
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
        .task(id: seeds.map(\.id) + onPage.map(\.id)) {
            guard !seeds.isEmpty else {
                suggestions = []
                return
            }
            var groups: [[Recommendations.Suggestion]] = []
            for seed in seeds {
                groups += await Recommendations.candidates(for: seed, catalog: catalog)
            }
            guard !Task.isCancelled else { return }
            // Same-Pokémon lists first for every seed, then same-set lists.
            let ordered = groups.enumerated().sorted { ($0.offset % 2, $0.offset) < ($1.offset % 2, $1.offset) }.map(\.element)
            suggestions = Recommendations.rank(ordered, excluding: Set(selected.map(\.id) + onPage.map(\.id)))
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
                                .foregroundStyle(BindleColor.onAccent)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(BindleColor.accentFill))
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
