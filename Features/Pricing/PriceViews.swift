import SwiftUI

/// Card detail price block: latest market price per source and printing,
/// with last-updated date (PRD: Prices, Display).
struct CardPriceSection: View {
    let card: CardRef
    @Environment(PriceStore.self) private var store
    @State private var rows: [PriceDetail]?
    @State private var history: [PricePoint] = []

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Price")
                .font(BindleFont.title)
                .tracking(BindleTracking.title)
                .foregroundStyle(BindleColor.ink)
            if let rows, !rows.isEmpty {
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(row.sourceLabel) · \(row.variantLabel)")
                                .font(BindleFont.body)
                                .foregroundStyle(BindleColor.ink)
                            Text("Market price, updated \(row.updatedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(BindleFont.meta)
                                .foregroundStyle(BindleColor.secondaryInk)
                        }
                        Spacer()
                        Text(Money.format(row.marketPrice, currency: row.currency))
                            .font(BindleFont.body(.semibold).monospacedDigit())
                            .foregroundStyle(BindleColor.ink)
                    }
                    .accessibilityElement(children: .combine)
                    if let trend = PriceTrend(history, seriesID: row.id) {
                        PriceSparkline(trend: trend, title: "\(row.sourceLabel) · \(row.variantLabel)")
                    }
                }
                Text("Prices are estimates for planning, not offers to buy or sell.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            } else if rows != nil {
                Text("No price data")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("price.none")
            } else {
                SkeletonTextRows(count: 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: card.id) {
            rows = (try? await store.buyService.detail(for: card)) ?? []
            history = (try? await store.buyService.history(for: card)) ?? []
        }
    }
}

/// "Buy on TCGplayer" / "Buy on eBay" for one card, with the affiliate
/// disclosure shown before the user leaves the app (PRD: Buy Now rules).
/// Shows nothing when there is no marketplace match.
struct BuyButtons: View {
    let card: CardRef
    @Environment(PriceStore.self) private var store
    @Environment(\.openURL) private var openURL
    /// Outlined on a card's page, plain in the Buy sheet.
    var otherKind: PillButtonStyle.Kind = .secondary
    @State private var links: [BuyLink] = []

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            if !links.isEmpty {
                // Side by side when they fit, stacked at large text sizes.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: BindleSpacing.sm) { buyButtons }
                    VStack(alignment: .leading, spacing: BindleSpacing.sm) { buyButtons }
                }
                Text(links.contains(where: \.isAffiliate)
                     ? "Affiliate link — price to you does not change. Opens the marketplace in your browser."
                     : "Opens the marketplace in your browser.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: card.id) {
            links = (try? await store.buyService.buyLinks(for: card)) ?? []
        }
    }

    private var buyButtons: some View {
        ForEach(links) { link in
            Button(link.label) { open(link) }
                .buttonStyle(PillButtonStyle(kind: link.provider == "tcgplayer" ? .primary : otherKind))
                .accessibilityIdentifier("buy.\(link.provider)")
        }
    }

    /// `openURL` hands the link to iOS, which opens the user's default browser
    /// (or the marketplace's own app), never an in-app Safari view.
    private func open(_ link: BuyLink) {
        let service = store.buyService
        Task { await service.recordClick(link, card: card) }
        openURL(link.url)
    }
}

/// Buy sheet for a wanted slot in the builder or wishlist.
struct BuySheet: View {
    let card: CardRef
    @Environment(PriceStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                HStack(spacing: BindleSpacing.sm) {
                    CardThumbnail(card: card).frame(width: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.name).font(BindleFont.title).tracking(BindleTracking.title).foregroundStyle(BindleColor.ink)
                        Text(card.subtitle).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                        Text(store.price(for: card).map { Money.format($0.marketPrice) } ?? "No price data")
                            .font(BindleFont.body.monospacedDigit())
                            .foregroundStyle(BindleColor.ink)
                    }
                }
                BuyButtons(card: card, otherKind: .plain)
                Spacer()
            }
            .padding(BindleSpacing.pageMargin)
            .background(BindleColor.background)
            .navigationTitle("Buy this card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Close") { dismiss() }
                }
                .plainToolbarItem()
            }
        }
        .presentationDetents([.medium])
        // Solid, so a blue action button behind a half-height sheet never shows through.
        .presentationBackground(BindleColor.background)
        .task { await store.load([card]) }
    }
}

/// "$86 to complete · 6/9 owned", falling back to the owned count alone.
struct PageMoneyLabel: View {
    let grid: PageGrid
    /// Off where the ownership count is already shown (the feed's creator row).
    var showsProgress = true
    @Environment(PriceStore.self) private var store

    var body: some View {
        let value = store.value(of: grid)
        Text([value.costLabel, showsProgress ? grid.progress.label : nil].compactMap { $0 }.joined(separator: " · "))
            .task(id: grid.cards.map(\.id)) { await store.load(grid.cards) }
    }
}
