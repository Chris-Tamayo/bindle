import SwiftData
import SwiftUI

/// Instagram-style card picker (PRD v1.4 A, I): tabs for Search, Owned and
/// Wishlist; tap cards to select them in order, then add the whole batch at
/// once. The selection survives tab switches. Search shows cards recommended
/// for the page until you type (every card when there's nothing to go on).
/// Add closes the picker; + on the page opens it again.
struct MultiCardPicker: View {
    var title = "Add cards"
    /// Empty pockets left on the page; nil when there is no limit (wishlist).
    var openPockets: Int?
    var cardsOnPage: Set<String> = []
    /// The page's cards, so recommendations can fit the page.
    var pageCards: [CardRef] = []
    /// The page's card bank: already set aside, so not recommended again.
    var bankCards: Set<String> = []
    var initialSource: PickerSource = .search
    /// Shows "put the rest on a new page" when the selection doesn't fit.
    var canAddPageForRest = false
    /// Offers only this set's cards, for a master set's card bank.
    var scope: BinderDashboard.SetScope?
    /// The picks in selection order, and whether overflow goes to a new page.
    let onAdd: ([CardSelection.Pick], Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cardCatalog) private var catalog
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]
    @Query(sort: \WishlistItem.createdAt, order: .reverse) private var items: [WishlistItem]

    @State private var source: PickerSource?
    @State private var selection = CardSelection()
    @State private var text = ""
    @State private var searchModel: CardSearchModel?
    @State private var isConfirmingOverflow = false
    /// For the strip: fit the latest picks and the page, without the picks.
    @State private var suggestions: [Recommendations.Suggestion] = []
    /// For blank Search: fit the page alone, so the grid holds still while
    /// you tap through it. From the picks when the page is empty.
    @State private var pageSuggestions: [Recommendations.Suggestion] = []
    @State private var path = NavigationPath()
    @State private var scanning = false
    /// Suggestions step aside while typing (see `tracksKeyboard`).
    @State private var isKeyboardUp = false

    private var current: PickerSource { source ?? initialSource }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                BindleSearchField(text: $text, prompt: current.searchPrompt)
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                UnderlineTabs(
                    options: PickerSource.allCases,
                    selection: Binding(get: { current }, set: { source = $0 }),
                    title: \.title,
                    identifier: "picker.source"
                )
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.top, BindleSpacing.xxs)
                // Same cap as the bottom bar: at accessibility sizes on a small
                // phone the field, tabs and filters took the whole sheet above the
                // keyboard, leaving no row of results to tap.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                content
                    .frame(maxHeight: .infinity)
            }
            .background(BindleColor.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { bottomArea }
            .cardDestinations(path: $path)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    HeaderIconButton("Scan a card", systemImage: "camera.viewfinder") { scanning = true }
                        .accessibilityIdentifier("picker.scan")
                }
                .plainToolbarItem()
            }
            .fullScreenCover(isPresented: $scanning) {
                // A card in hand is owned: it joins the selection as owned.
                ScanView(mode: .pick { card in
                    if !selection.contains(card) { selection.toggle(card, state: .owned) }
                })
            }
            .confirmSheet(isPresented: $isConfirmingOverflow) {
                ConfirmPrompt(
                    title: "Not enough empty pockets",
                    message: CardSelection.overflowMessage(selected: selection.count, openPockets: openPockets ?? 0),
                    actions: overflowActions,
                    cancelTitle: "Keep choosing"
                )
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if searchModel == nil { searchModel = CardSearchModel(catalog: catalog, scope: scope) }
        }
        .task(id: searchModel == nil) { await searchModel?.loadScope() }
        .tracksKeyboard($isKeyboardUp)
        .onChange(of: text) { _, newValue in
            if current == .search { searchModel?.query = newValue }
        }
        // "Clear search" empties the search itself: the field follows.
        .onChange(of: searchModel?.query) { _, newValue in
            if current == .search, let newValue, newValue != text { text = newValue }
        }
        .onChange(of: current) { _, newValue in
            if newValue == .search { searchModel?.query = text }
        }
        .task(id: selection.picks.map(\.card.id) + pageCards.map(\.id)) {
            let picked = selection.picks.map(\.card)
            let taken = cardsOnPage.union(pageCards.map(\.id)).union(bankCards)
            let latest = await recommend(selected: picked, onPage: pageCards, excluding: taken.union(picked.map(\.id)))
            guard !Task.isCancelled else { return }
            suggestions = latest
            guard pageCards.isEmpty || pageSuggestions.isEmpty else { return }
            let forPage = await recommend(selected: pageCards.isEmpty ? picked : [], onPage: pageCards,
                                          excluding: taken, limit: 12)
            guard !Task.isCancelled else { return }
            pageSuggestions = forPage
        }
    }

    private func recommend(selected: [CardRef], onPage: [CardRef], excluding: Set<String>,
                           limit: Int = 6) async -> [Recommendations.Suggestion] {
        await Recommendations.load(selected: selected, onPage: onPage, excluding: excluding, catalog: catalog,
                                   limit: limit) { [scope] in scope?.contains($0) ?? true }
    }

    @ViewBuilder
    private var content: some View {
        switch current {
        case .search:
            if let searchModel { catalogResults(searchModel) }
        case .owned:
            localGrid(
                PickerLibrary.filter(inScope(ownedLibrary), text: text),
                empty: scope.map { ("No owned cards from \($0.label)", "Cards from it that you mark owned show up here.") }
                    ?? ("No owned cards yet", "Cards you mark owned show up here.")
            )
        case .wishlist:
            localGrid(
                PickerLibrary.filter(inScope(PickerLibrary.wishlist(pages: pages.compactMap(\.wishlistPage), items: items)), text: text),
                empty: scope.map { ("No wanted cards from \($0.label)", "Cards from it that you want show up here.") }
                    ?? ("Your wishlist is empty", "Wanted cards from your pages and cards you save show up here.")
            )
        }
    }

    private func catalogResults(_ model: CardSearchModel) -> some View {
        VStack(spacing: 0) {
            if let scope {
                Text("Cards from \(scope.label)")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.vertical, BindleSpacing.sm)
                    .accessibilityIdentifier("picker.scope")
            } else {
                CardFilterBar(model: model)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            if showsRecommendedGrid {
                recommendedGrid
            } else {
                searchResults(model)
            }
        }
    }

    /// Search before anything is typed: the cards that fit the page.
    private var recommendedGrid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                Text("Recommended for this page")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Self.columns, spacing: BindleSpacing.md) {
                    ForEach(pageSuggestions) { suggestion in
                        cell(suggestion.card, identifier: "recommended.\(suggestion.card.providerId)", reason: suggestion.reason)
                    }
                }
            }
            .padding(.horizontal, BindleSpacing.md)
            .padding(.vertical, BindleSpacing.sm)
        }
        .accessibilityIdentifier("picker.recommendedGrid")
        .task(id: pageSuggestions.map(\.id)) { await prices.load(pageSuggestions.map(\.card)) }
    }

    private var showsRecommendedGrid: Bool {
        current == .search && searchModel?.isBlank == true && !pageSuggestions.isEmpty
    }

    private func searchResults(_ model: CardSearchModel) -> some View {
        CardSearchResults(
            model: model,
            layout: CardSearchLayout.three.effective(accessibilitySize: typeSize.isAccessibilitySize)
        ) { card in
            Button { toggle(card) } label: {
                CardResultRow(card: card, badge: badge(for: card))
            }
            .buttonStyle(.plain)
            .modifier(PickAccessibility(card: card, number: selection.number(of: card)))
        } cell: { card in
            cell(card)
        }
        .task(id: model.loadedCards.map(\.id)) { await prices.load(model.loadedCards) }
    }

    private func localGrid(_ cards: [CardRef], empty: (String, String)) -> some View {
        Group {
            if cards.isEmpty {
                EmptyStateView(
                    title: text.isEmpty ? empty.0 : "No matches",
                    message: text.isEmpty ? empty.1 : "Nothing matches \u{201C}\(text)\u{201D}."
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: Self.columns, spacing: BindleSpacing.md) {
                        ForEach(cards) { cell($0) }
                    }
                    .padding(.horizontal, BindleSpacing.md)
                    .padding(.vertical, BindleSpacing.sm)
                }
                .task(id: cards.map(\.id)) { await prices.load(cards) }
            }
        }
    }

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3)

    private func cell(_ card: CardRef, identifier: String? = nil, reason: String? = nil) -> some View {
        let number = selection.number(of: card)
        return Button { toggle(card) } label: {
            VStack(alignment: .leading, spacing: 2) {
                CardGridCell(card: card, isOwned: ownedIDs.contains(card.id), price: prices.price(for: card))
                    .overlay(alignment: .topTrailing) { PickBadge(number: number) }
                    .overlay {
                        CardShape()
                            .strokeBorder(BindleColor.accent, lineWidth: number == nil ? 0 : 3)
                            .padding(-3)
                            .accessibilityHidden(true)
                    }
                if let reason {
                    Text(reason)
                        .font(.inter(.caption2))
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("View details", systemImage: "info.circle") { path.append(card) }
        }
        .modifier(PickAccessibility(card: card, number: number, identifier: identifier))
    }
}

// MARK: Bottom bar and adding

extension MultiCardPicker {
    private var bottomArea: some View {
        VStack(spacing: 0) {
            // Blank Search shows the suggestions as its grid; the strip would repeat them.
            if !isKeyboardUp && !showsRecommendedGrid {
                RecommendedStrip(
                    suggestions: suggestions,
                    number: { selection.number(of: $0) }, toggle: { toggle($0, from: .search) }
                )
            }
            bottomBar
        }
    }

    private var bottomBar: some View {
        // Done lives here, not in the navigation bar, which hides its buttons
        // while the search field is active.
        HStack(spacing: BindleSpacing.sm) {
            Button("Done") { dismiss() }
                .font(.inter(.subheadline, .semibold))
                .lineLimit(1)
                .fixedSize()
                .frame(minHeight: BindleMetrics.minTapTarget)
                .accessibilityIdentifier("picker.done")
            Text(selection.isEmpty ? "Tap cards to select" : "\(selection.count) selected")
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.ink)
                .lineLimit(2)
                .accessibilityIdentifier("picker.count")
            Spacer(minLength: 0)
            Button(selection.isEmpty ? "Add" : selection.addLabel) { add() }
                .font(.inter(.subheadline, .semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(BindleColor.onAccent)
                .padding(.horizontal, 18)
                .frame(minHeight: 48)
                .background(Rectangle().fill(BindleColor.accentFill))
                .overlay(Rectangle().strokeBorder(BindleColor.actionBorder, lineWidth: BindleMetrics.hairlineWidth))
                .opacity(selection.isEmpty ? 0.5 : 1)
                .disabled(selection.isEmpty)
                .accessibilityIdentifier("picker.add")
        }
        .padding(.horizontal, BindleSpacing.md)
        .padding(.vertical, BindleSpacing.xs)
        // Same cap as the builder's bar: at accessibility sizes the bar would
        // otherwise break "Done" and "Add" mid-word and cover half the list.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(.regularMaterial)
    }

    private var overflowActions: [ConfirmAction] {
        let open = openPockets ?? 0
        var choices: [ConfirmAction] = []
        if open > 0 {
            choices.append(ConfirmAction(open == 1 ? "Add the first card" : "Add the first \(open)") {
                commit(newPageForRest: false)
            })
        }
        if canAddPageForRest {
            choices.append(ConfirmAction(open > 0 ? "Add \(open), put the rest on a new page" : "Put them on a new page") {
                commit(newPageForRest: true)
            })
        }
        return choices
    }

    private func badge(for card: CardRef) -> String? {
        if let number = selection.number(of: card) { return "Selected \(number)" }
        return cardsOnPage.contains(card.id) ? "On this page" : nil
    }

    private var ownedIDs: Set<String> {
        OwnedSet(ownedCards).ids
    }

    private func inScope(_ cards: [CardRef]) -> [CardRef] {
        scope.map { cards.filter($0.contains) } ?? cards
    }

    private var ownedLibrary: [CardRef] {
        PickerLibrary.owned(OwnedCollection.entries(ownedCards.compactMap(OwnedCollection.Owned.init), pages: pages.map(\.ownedInput)))
    }

    private func toggle(_ card: CardRef, from source: PickerSource? = nil) {
        selection.toggle(card, state: (source ?? current).defaultState(for: card, ownedIDs: ownedIDs))
        // A pick ends the typing: the keyboard goes, and suggestions for the pick show.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func add() {
        if let openPockets, selection.count > openPockets {
            isConfirmingOverflow = true
        } else {
            commit(newPageForRest: false)
        }
    }

    private func commit(newPageForRest: Bool) {
        onAdd(selection.picks, newPageForRest)
        dismiss()
    }
}
