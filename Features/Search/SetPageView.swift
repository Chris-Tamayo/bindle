import SwiftData
import SwiftUI

/// A set's page, from the set name on a card (Chris, 2026-12-23): its picture,
/// size and year, "Start master set binder", and every card in set order.
struct SetPageView: View {
    /// The card it was opened from; its set is looked up in the catalog.
    let card: CardRef

    private enum Phase {
        case loading
        case loaded(CardSetSummary, [CardRef])
        case missing
        case failed
    }

    @Environment(\.cardCatalog) private var catalog
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]
    @State private var phase: Phase = .loading

    var body: some View {
        ZStack {
            switch phase {
            case .loading:
                SkeletonCardResults(columns: columns, spacing: CardSearchLayout.three.spacing)
            case .loaded(let set, let cards):
                content(set, cards)
            case .missing:
                EmptyStateView(title: "Set not found", message: "\(card.setName) isn't in the card catalog yet.")
            case .failed:
                EmptyStateView(
                    title: "This set didn't load",
                    message: "Check your connection and try again.",
                    actionTitle: "Retry",
                    actionKind: .selected
                ) {
                    Task { await load() }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BindleColor.background)
        .navigationTitle(card.setName)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .task {
            // Coming back from a card keeps the set as it was.
            if case .loaded = phase { return }
            await load()
        }
    }

    // MARK: Pieces

    private func content(_ set: CardSetSummary, _ cards: [CardRef]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                header(set, count: cards.count)
                StartMasterSetButton(cardSet: set, source: "set")
                grid(cards)
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.sm)
        }
        .accessibilityIdentifier("setPage")
        .task(id: cards.count) { await prices.load(cards) }
    }

    private func header(_ set: CardSetSummary, count: Int) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            SetArtwork(set: set, width: 160, height: 88)
            Text(set.name)
                .font(BindleFont.title)
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(set.detail.isEmpty ? "\(count) cards" : set.detail)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityIdentifier("setPage.detail")
        }
    }

    @ViewBuilder
    private func grid(_ cards: [CardRef]) -> some View {
        if let columns {
            let owned = OwnedSet(ownedCards).ids
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: CardSearchLayout.three.spacing, alignment: .top), count: columns
                ),
                spacing: BindleSpacing.md
            ) {
                ForEach(cards) { card in
                    link(card) { CardGridCell(card: card, isOwned: owned.contains(card.id), price: prices.price(for: card)) }
                }
            }
        } else {
            LazyVStack(alignment: .leading, spacing: BindleSpacing.sm) {
                ForEach(cards) { card in
                    link(card) { CardResultRow(card: card) }
                }
            }
        }
    }

    private func link(_ card: CardRef, @ViewBuilder label: () -> some View) -> some View {
        // A destination, not a value: this page is also pushed inside the card
        // picker, whose stack has no destination for a card.
        NavigationLink { CardDetailView(card: card) } label: { label() }
            .buttonStyle(.plain)
            .accessibilityIdentifier("setPage.card.\(card.providerId)")
    }

    /// Three across, or a list at accessibility text sizes, as in Search.
    private var columns: Int? {
        CardSearchLayout.three.effective(accessibilitySize: typeSize.isAccessibilitySize).columns
    }

    private func load() async {
        phase = .loading
        do {
            guard let set = try await catalog.set(of: card) else {
                phase = .missing
                return
            }
            phase = .loaded(set, try await catalog.cards(inSet: set))
        } catch {
            // Leaving mid-load cancels the request; the next visit loads again.
            if !Task.isCancelled { phase = .failed }
        }
    }
}
