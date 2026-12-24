import SwiftUI

/// Bottom-sheet card picker (PRD: Builder, Card picker).
struct CardPickerSheet: View {
    /// Cards already on the page, marked so duplicates are a choice, not an accident.
    var cardsOnPage: Set<String> = []
    var title = "Add card"
    /// Prefilled search, e.g. the name a scan read.
    var initialQuery = ""
    /// The camera button; off when the picker is itself opened from a scan.
    var allowsScan = true
    let onPick: (CardRef) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cardCatalog) private var catalog
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: CardSearchModel?
    /// The screens open over the results. A Button, not a NavigationLink, opens a card:
    /// in a List row a NavigationLink adds a chevron and takes half the row.
    @State private var path = NavigationPath()
    @State private var scanning = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let model {
                    content(model)
                } else {
                    Color.clear
                }
            }
            .background(BindleColor.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
                if allowsScan {
                    ToolbarItem(placement: .primaryAction) {
                        HeaderIconButton("Scan a card", systemImage: "camera.viewfinder") { scanning = true }
                            .accessibilityIdentifier("picker.scan")
                    }
                    .plainToolbarItem()
                }
            }
            .fullScreenCover(isPresented: $scanning) {
                ScanView(mode: .pick { card in
                    onPick(card)
                    dismiss()
                })
            }
            .cardDestinations(path: $path)
            .navigationDestination(for: PickableCardRoute.self) { route in
                CardDetailView(card: route.card) {
                    onPick(route.card)
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
        // Solid, so a blue action button behind a half-height sheet never shows through.
        .presentationBackground(BindleColor.background)
        .presentationDragIndicator(.visible)
        .onAppear {
            if model == nil {
                let model = CardSearchModel(catalog: catalog)
                model.query = initialQuery
                self.model = model
            }
        }
    }

    private func content(_ model: CardSearchModel) -> some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            BindleSearchField(text: $model.query, prompt: "Card name, set or number")
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.top, BindleSpacing.xs)
            CardFilterBar(model: model)
            // Three across like Search (redesign mock); a list at accessibility sizes.
            CardSearchResults(
                model: model,
                layout: CardSearchLayout.three.effective(accessibilitySize: typeSize.isAccessibilitySize)
            ) { card in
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
                        path.append(PickableCardRoute(card: card))
                    } label: {
                        Image(systemName: "info.circle")
                            .foregroundStyle(BindleColor.secondaryInk)
                            .frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Details for \(card.name)")
                }
            } cell: { card in
                Button {
                    onPick(card)
                    dismiss()
                } label: {
                    CardGridCell(card: card, isOwned: false, price: prices.price(for: card))
                        .overlay(alignment: .topLeading) {
                            if cardsOnPage.contains(card.id) { OnPageBadge() }
                        }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Details", systemImage: "info.circle") { path.append(PickableCardRoute(card: card)) }
                }
                .accessibilityIdentifier("card.\(card.providerId)")
            }
        }
        .task(id: model.loadedCards.map(\.id)) { await prices.load(model.loadedCards) }
    }
}

/// A card opened from the picker's own results, whose details can pick it.
private struct PickableCardRoute: Hashable {
    let card: CardRef
}

/// "On this page" on a grid cell, so a duplicate is a choice.
private struct OnPageBadge: View {
    var body: some View {
        Text("On this page")
            .font(BindleFont.badge)
            .foregroundStyle(BindleColor.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Rectangle().fill(BindleColor.surface))
            .padding(4)
    }
}
