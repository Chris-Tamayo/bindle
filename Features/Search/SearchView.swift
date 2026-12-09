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
                        CardFilterBar(model: cardModel)
                        CardSearchResults(model: cardModel) { card in
                            NavigationLink(value: card) { CardResultRow(card: card) }
                                .accessibilityIdentifier("search.card.\(card.providerId)")
                        }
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
                prompt: scope == .pages ? "Pokémon, like Entei" : "Card name, set or number"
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

#Preview {
    SearchView()
}
