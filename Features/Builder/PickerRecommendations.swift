import SwiftUI

/// "Recommended for this page" inside the picker (PRD v1.4 I, rules from J):
/// cards that fit what the page's cards share (`PageThemes`): missing
/// evolutions, the same Pokémon, the same set. Each suggestion says why. Tapping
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

    /// A set's cards by its name. Looked up as a set, because searching for
    /// "Base Set" or "151" by text mostly finds other sets.
    static func cards(inSet name: String, language: CardLanguage?, catalog: any CardCatalog) async -> [CardRef] {
        guard let sets = try? await catalog.sets(language: language),
              let set = sets.first(where: { $0.name == name }) else { return [] }
        return (try? await catalog.cards(inSet: set)) ?? []
    }
}

extension Recommendations {
    /// Cards that fit the page and the picks together. At a tie the latest
    /// pick's themes come first. The catalog has no artist, so "same artist"
    /// isn't here (decisions.md, 2026-12-23). None when there is nothing to
    /// base them on. `isAllowed` narrows them, for a master set's bank.
    static func load(selected: [CardRef], onPage: [CardRef], excluding: Set<String>, catalog: any CardCatalog,
                     limit: Int = 6, isAllowed: (CardRef) -> Bool = { _ in true }) async -> [Suggestion] {
        let cards = selected.reversed() + onPage
        guard !cards.isEmpty else { return [] }
        let language = PageThemes.language(of: cards)
        // The four strongest themes are plenty.
        let themes = Array(PageThemes.themes(on: cards).prefix(4))
        let found = await withTaskGroup(of: (PageThemes.Theme, [CardRef]).self) { group in
            for theme in themes {
                if case .set(let name) = theme {
                    let rarities = Set(cards.filter { $0.setName == name }.compactMap(\.rarity))
                    group.addTask {
                        (theme, await setCards(name, rarities: rarities, language: language, catalog: catalog))
                    }
                    continue
                }
                for query in PageThemes.queries(for: theme) {
                    let request = CardSearchRequest(query: query, language: language, limit: 20)
                    group.addTask { (theme, (try? await catalog.search(request)) ?? []) }
                }
            }
            return await group.reduce(into: [PageThemes.Theme: [CardRef]]()) { $0[$1.0, default: []] += $1.1 }
        }
        return PageThemes.suggestions(themes: themes, results: found.mapValues { $0.filter(isAllowed) },
                                      excluding: excluding, language: language, limit: limit)
    }

    /// A set's cards, the rarities the page has from it first, so an
    /// illustration rare brings up the set's other illustration rares.
    private static func setCards(_ name: String, rarities: Set<String>, language: CardLanguage?,
                                 catalog: any CardCatalog) async -> [CardRef] {
        let cards = await cards(inSet: name, language: language, catalog: catalog)
        func matches(_ card: CardRef) -> Bool { card.rarity.map(rarities.contains) ?? false }
        return cards.filter(matches) + cards.filter { !matches($0) }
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
