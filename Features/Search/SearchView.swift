import SwiftData
import SwiftUI

/// Search tab: cards only. Page search lives on Discover, with the
/// community, and card detail links to the pages that use a card.
struct SearchView: View {
    @Environment(\.cardCatalog) private var catalog
    @State private var text = ""
    @State private var cardModel: CardSearchModel?
    /// Three across by default (redesign mock). The key is new in v2 so a list
    /// choice saved by an earlier build, or left by a UI test run, doesn't stick.
    @AppStorage(CardSearchLayout.storageKey) private var cardLayout: CardSearchLayout = .three
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let cardModel {
                    HStack(spacing: 0) {
                        CardFilterBar(model: cardModel)
                        // Accessibility sizes always show the list (see effective(accessibilitySize:)).
                        if !typeSize.isAccessibilitySize {
                            CardLayoutToggle(layout: $cardLayout)
                                .padding(.trailing, BindleSpacing.xs)
                        }
                    }
                    cardResults(cardModel)
                }
                Spacer(minLength: 0)
            }
            .background(BindleColor.background)
            .navigationTitle("Search")
            // Inline, as it settles anyway: with the filter row (a horizontal
            // scroll view) first under the bar, a large title briefly drew on
            // top of the EN/JP chips and pushed the search field below them.
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $text,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Card, set or number"
            )
            .onChange(of: text) { _, newValue in
                cardModel?.query = newValue
            }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
        }
        .onAppear {
            if cardModel == nil { cardModel = CardSearchModel(catalog: catalog) }
        }
    }
}

extension SearchView {
    private func cardResults(_ model: CardSearchModel) -> some View {
        let owned = ownedCardIDs
        let layout = cardLayout.effective(accessibilitySize: typeSize.isAccessibilitySize)
        return CardSearchResults(model: model, layout: layout) { card in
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

    /// Cards marked owned on any page, for the check badge.
    private var ownedCardIDs: Set<String> {
        Set(pages.flatMap { $0.grid.slots.filter { $0.state == .owned }.compactMap(\.card?.id) })
    }
}

#Preview {
    SearchView()
}
