import SwiftUI

/// Search tab. Phase 2: cards. Pages, sets and creators arrive with
/// publishing in Phase 4 (PRD: Search entry points).
struct SearchView: View {
    @Environment(\.cardCatalog) private var catalog
    @State private var model: CardSearchModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    content(model)
                } else {
                    Color.clear
                }
            }
            .background(BindleColor.background)
            .navigationTitle("Search")
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
        }
        .onAppear {
            if model == nil { model = CardSearchModel(catalog: catalog) }
        }
    }

    private func content(_ model: CardSearchModel) -> some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            CardFilterBar(model: model)
            CardSearchResults(model: model) { card in
                NavigationLink(value: card) {
                    CardResultRow(card: card)
                }
                .accessibilityIdentifier("search.card.\(card.providerId)")
            }
        }
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search a card, like Entei")
    }
}

#Preview {
    SearchView()
}
