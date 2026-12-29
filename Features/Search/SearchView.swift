import SwiftData
import SwiftUI

/// Search tab: cards only. Page search lives on Discover, with the
/// community, and card detail links to the pages that use a card.
struct SearchView: View {
    @Environment(\.cardCatalog) private var catalog
    @State private var text = ""
    @State private var cardModel: CardSearchModel?
    @State private var scanning = false
    /// Three across by default (redesign mock). The key is new in v2 so a list
    /// choice saved by an earlier build, or left by a UI test run, doesn't stick.
    @AppStorage(CardSearchLayout.storageKey) private var cardLayout: CardSearchLayout = .three
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path = NavigationPath()
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Every tab gets the same left-aligned header (owner, 2026-12-11).
                ScreenHeader("Search") {
                    // Free and unlimited, recognised on the phone (owner, 2026-12-12).
                    HeaderIconButton("Scan a card", systemImage: "camera.viewfinder") { scanning = true }
                        .accessibilityIdentifier("search.scan")
                }
                BindleSearchField(text: $text, prompt: "Card, set or number")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
                    .padding(.bottom, BindleSpacing.xxs)
                if let cardModel {
                    HStack(spacing: 0) {
                        CardFilterBar(model: cardModel)
                        if cardModel.selectedSet == nil { layoutToggle }
                    }
                    if let set = cardModel.selectedSet {
                        // The layout buttons move down here, so the set's name has room above.
                        HStack(spacing: 0) {
                            StartMasterSetButton(cardSet: set, source: "search")
                                .padding(.horizontal, BindleSpacing.pageMargin)
                            layoutToggle
                        }
                    }
                    cardResults(cardModel)
                }
                Spacer(minLength: 0)
            }
            .background(BindleColor.background)
            .rootScreen(title: "Search")
            .onChange(of: text) { _, newValue in
                cardModel?.query = newValue
            }
            .cardDestinations(path: $path)
            .fullScreenCover(isPresented: $scanning) { ScanView(mode: .collect) }
        }
        .onAppear {
            if cardModel == nil { cardModel = CardSearchModel(catalog: catalog) }
        }
    }
}

extension SearchView {
    /// Accessibility sizes always show the list (see effective(accessibilitySize:)).
    @ViewBuilder private var layoutToggle: some View {
        if !typeSize.isAccessibilitySize {
            CardLayoutToggle(layout: $cardLayout)
                .padding(.trailing, BindleSpacing.xs)
        }
    }

    private func cardResults(_ model: CardSearchModel) -> some View {
        let owned = ownedCardIDs
        let layout = cardLayout.effective(accessibilitySize: typeSize.isAccessibilitySize)
        return CardSearchResults(
            model: model, layout: layout,
            idleHint: "Type a card name, set or number, or pick a set."
        ) { card in
            NavigationLink(value: card) { CardResultRow(card: card) }
                .accessibilityIdentifier("search.card.\(card.providerId)")
        } cell: { card in
            NavigationLink(value: card) {
                CardGridCell(card: card, isOwned: owned.contains(card.id), price: prices.price(for: card))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.card.\(card.providerId)")
        }
        // One price request per result page, not per cell.
        .task(id: model.loadedCards.map(\.id)) { await prices.load(model.loadedCards) }
    }

    /// Cards you own, for the check badge.
    private var ownedCardIDs: Set<String> { OwnedSet(ownedCards).ids }
}

#Preview {
    SearchView()
}
