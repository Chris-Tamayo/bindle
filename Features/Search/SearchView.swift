import SwiftData
import SwiftUI

/// Search tab: Cards and Pages (PRD: Search entry points). Searching pages by
/// a Pokémon name is the headline differentiator: "Entei" shows the most
/// saved public pages with any Entei card.
struct SearchView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case pages = "Pages"
        case cards = "Cards"
        var id: String { rawValue }
    }

    @Environment(\.cardCatalog) private var catalog
    @Environment(\.discovery) private var discovery
    @State private var scope: Scope = .pages
    @State private var text = ""
    @State private var cardModel: CardSearchModel?
    @State private var pageModel: PageSearchModel?
    @AppStorage("search.cardLayout") private var cardLayout: CardSearchLayout = .three
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Search", selection: $scope) {
                    ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, BindleSpacing.sm)
                .padding(.top, BindleSpacing.xs)

                switch scope {
                case .cards:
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
                case .pages:
                    if let pageModel {
                        PageFilterBar(model: pageModel)
                        PageSearchResults(model: pageModel)
                    }
                }
                Spacer(minLength: 0)
            }
            .background(BindleColor.background)
            .navigationTitle("Search")
            .searchable(
                text: $text,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: scope == .pages ? "Pokémon" : "Card, set or number"
            )
            .onChange(of: text) { _, newValue in
                cardModel?.query = newValue
                pageModel?.species = newValue
            }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
        }
        .onAppear {
            if cardModel == nil { cardModel = CardSearchModel(catalog: catalog) }
            if pageModel == nil { pageModel = PageSearchModel(discovery: discovery) }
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
