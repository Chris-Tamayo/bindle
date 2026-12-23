import SwiftUI

/// "Complete this page" under the pockets (PRD v1.4 J): up to six cards that
/// fit the page's theme, each with its reason. Tap one to put it in the
/// next empty pocket as wanted (owned if it's owned elsewhere, like the
/// bank), or hold and drag it onto a pocket, as with the card bank. Hidden
/// until the page has two cards, and once it's full, so it never adds a page
/// and no limit is reached.
struct CompletePageRow: View {
    let page: Page
    let ownedPrintings: Set<String>
    let drag: CardDrag

    @Environment(\.modelContext) private var context
    @Environment(\.cardCatalog) private var catalog
    @State private var suggestions: [Recommendations.Suggestion] = []

    var body: some View {
        let grid = page.grid
        let cards = grid.cards
        VStack(spacing: 0) {
            // Not a Group: an empty Group never appears, so its task would never run.
            Color.clear.frame(height: 0)
            if CompletePage.shouldSuggest(for: grid) && !suggestions.isEmpty {
                content
            }
        }
        .task(id: cards.map(\.id) + page.bank.cards.map(\.id)) {
            await load(cards: cards, excluding: Set(cards.map(\.id) + page.bank.cards.map(\.id)))
        }
        .onChange(of: suggestions) { report() }
        .onChange(of: cards.map(\.id)) { report() }
        .onDisappear {
            drag.suggestionArea = nil
            drag.suggestionFrames = [:]
            drag.suggestionCards = [:]
        }
    }

    /// Tells the drag which cards it can pick up here.
    private func report() {
        let shown = CompletePage.shouldSuggest(for: page.grid) ? suggestions : []
        let ids = Set(shown.map(\.id))
        drag.suggestionCards = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, $0.card) })
        drag.suggestionFrames = drag.suggestionFrames.filter { ids.contains($0.key) }
        if shown.isEmpty { drag.suggestionArea = nil }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Complete this page")
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: BindleSpacing.sm) {
                    ForEach(suggestions) { cell($0) }
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drag.suggestionArea = $0 }
        }
        .padding(BindleSpacing.row)
        .background(Rectangle().fill(BindleColor.surface))
        .overlay(Rectangle().strokeBorder(BindleColor.hairline))
        .frame(maxWidth: 520)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("completePage")
    }

    private func cell(_ suggestion: Recommendations.Suggestion) -> some View {
        // A tap gesture, not a Button, like the card bank: a Button inside the
        // sideways scroll keeps the page's long press from picking the card up.
        VStack(alignment: .leading, spacing: 2) {
            CardThumbnail(card: suggestion.card)
                .frame(width: 72)
            Text(suggestion.card.name)
                .font(.inter(.caption, .semibold))
                .foregroundStyle(BindleColor.ink)
                .lineLimit(1)
            Text(suggestion.reason)
                .font(.inter(.caption2))
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 80, alignment: .leading)
        .opacity(drag.origin == .suggestion(suggestion.id) ? 0.25 : 1)
        .contentShape(Rectangle())
        .onTapGesture { add(suggestion.card) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            drag.suggestionFrames[suggestion.id] = $0
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(suggestion.card.name), \(suggestion.card.subtitle), \(suggestion.reason)")
        .accessibilityHint("Adds it to the next empty pocket as wanted. Or hold and drag it onto a pocket")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("completePage.\(suggestion.card.providerId)")
        .accessibilityAction { add(suggestion.card) }
    }

    private func load(cards: [CardRef], excluding: Set<String>) async {
        guard cards.count >= CompletePage.minimumCards else {
            suggestions = []
            return
        }
        let language = CompletePage.language(of: cards)
        // The four strongest themes are plenty for six suggestions.
        let themes = Array(CompletePage.themes(on: cards).prefix(4))
        var results: [CompletePage.Theme: [CardRef]] = [:]
        for theme in themes {
            if case .set(let name) = theme {
                results[theme] = await Recommendations.cards(inSet: name, language: language, catalog: catalog)
                continue
            }
            for query in CompletePage.queries(for: theme) {
                let request = CardSearchRequest(query: query, language: language, limit: 20)
                results[theme, default: []] += (try? await catalog.search(request)) ?? []
            }
        }
        guard !Task.isCancelled else { return }
        suggestions = CompletePage.suggestions(themes: themes, results: results, excluding: excluding, language: language)
    }

    private func add(_ card: CardRef) {
        var grid = page.grid
        guard let pocket = grid.slots.firstIndex(where: \.isEmpty) else { return }
        grid.setCard(card, at: pocket, state: ownedPrintings.contains(card.printingKey) ? .owned : .wanted)
        page.grid = grid
        BinderStore(context: context).persist()
        suggestions.removeAll { $0.card.id == card.id }
    }
}
