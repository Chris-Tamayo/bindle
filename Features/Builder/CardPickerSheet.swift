import SwiftUI

/// Bottom-sheet card picker (PRD: Builder, Card picker).
struct CardPickerSheet: View {
    /// Cards already on the page, marked so duplicates are a choice, not an accident.
    var cardsOnPage: Set<String> = []
    let onPick: (CardRef) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cardCatalog) private var catalog
    @State private var model: CardSearchModel?
    /// Card whose details are shown. A Button, not a NavigationLink, opens it:
    /// in a List row a NavigationLink adds a chevron and takes half the row.
    @State private var detailCard: CardRef?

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
            .navigationTitle("Add card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(item: $detailCard) { card in
                CardDetailView(card: card) {
                    onPick(card)
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if model == nil { model = CardSearchModel(catalog: catalog) }
        }
    }

    private func content(_ model: CardSearchModel) -> some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            CardFilterBar(model: model)
            CardSearchResults(model: model) { card in
                HStack(spacing: 0) {
                    Button {
                        onPick(card)
                        dismiss()
                    } label: {
                        CardResultRow(card: card, badge: cardsOnPage.contains(card.id) ? "On this page" : nil)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("card.\(card.providerId)")
                    Button {
                        detailCard = card
                    } label: {
                        Image(systemName: "info.circle")
                            .foregroundStyle(BindleColor.secondaryInk)
                            .frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Details for \(card.name)")
                }
            }
        }
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Card name, set or number")
    }
}
