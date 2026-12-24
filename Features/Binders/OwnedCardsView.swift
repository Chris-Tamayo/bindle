import SwiftData
import SwiftUI

/// Collection tab › Owned: every card you own, one row per printing, like the
/// Wishlist's all-cards list. Tap a card to open it and see where it lives.
struct OwnedCardsView: View {
    /// From the Collection tab's search bar, shared with the other segments.
    var searchText = ""

    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    @AppStorage("owned.sort") private var sort: OwnedCollection.Sort = .set
    @State private var filter = OwnedCollection.Filter()

    private var activeFilter: OwnedCollection.Filter {
        var active = filter
        active.text = searchText
        return active
    }

    var body: some View {
        let all = OwnedCollection.entries(ownedCards.compactMap(OwnedCollection.Owned.init),
                                          pages: pages.ownedInputs(OwnedSet(ownedCards)))
        let shown = OwnedCollection.apply(all, filter: activeFilter, sort: sort, prices: prices.prices)
        Group {
            if all.isEmpty {
                EmptyStateView(
                    title: "No owned cards yet",
                    message: "Cards you mark owned on your pages, or scan, show up here."
                )
            } else {
                List {
                    summary(all)
                        .bindleRow(vertical: BindleSpacing.sm)
                        .listRowSeparator(.hidden)
                    filterBar(all)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(BindleColor.background)
                        .listRowSeparator(.hidden)
                    if shown.isEmpty {
                        Text("No owned cards match.")
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                            .bindleRow()
                            .listRowSeparator(.hidden)
                            .accessibilityIdentifier("owned.noMatches")
                    }
                    ForEach(shown) { entry in
                        NavigationLink(value: entry.card) { row(entry) }
                            .bindleRow()
                            .accessibilityIdentifier("owned.entry.\(entry.card.name)")
                    }
                }
                .bindleList()
            }
        }
        .task(id: all.map(\.id)) { await prices.load(all.map(\.card)) }
    }

    /// Value of what you own, big and light like the Wishlist's cost to complete.
    private func summary(_ entries: [OwnedCollection.Entry]) -> some View {
        let value = OwnedCollection.value(entries, prices: prices.prices)
        let count = entries.count
        return VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            EyebrowLabel("Collection value")
            if value.priced == 0, entries.contains(where: { prices.isLoading($0.card) }) {
                SkeletonBlock(width: 160, height: 34).skeleton(label: "Loading collection value")
                    .padding(.vertical, BindleSpacing.xxs)
            } else {
                Text(value.priced > 0 ? Money.format(value.amount) : "No price data yet")
                    .font(value.priced > 0 ? BindleFont.display : BindleFont.title)
                    .tracking(value.priced > 0 ? BindleFont.screenTitleTracking : 0)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("owned.value")
            }
            let cards = "\(count) card\(count == 1 ? "" : "s")"
            Text(value.priced > 0 && value.priced < count ? "\(cards) · based on \(value.priced) with prices" : cards)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityIdentifier("owned.count")
        }
    }

    private func filterBar(_ entries: [OwnedCollection.Entry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BindleSpacing.xs) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(OwnedCollection.Sort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Label(sort.title, systemImage: "arrow.up.arrow.down")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                // Full label in the scrolling row, never clipped.
                .fixedSize()
                .accessibilityIdentifier("owned.sort")
                chip("EN", selected: filter.language == .en) { filter.language = filter.language == .en ? nil : .en }
                chip("JP", selected: filter.language == .ja) { filter.language = filter.language == .ja ? nil : .ja }
                Menu {
                    Button("All sets") { filter.setName = nil }
                    ForEach(OwnedCollection.setNames(entries), id: \.self) { name in
                        Button(name) { filter.setName = name }
                    }
                } label: {
                    // A Label, like Sort: iOS 18 gives a Menu's bare Text label a one-line, tight-height box that can clip.
                    Label(filter.setName ?? "Set", systemImage: "square.stack")
                }
                .buttonStyle(PillButtonStyle(kind: filter.setName == nil ? .secondary : .selected, compact: true))
                // Full label in the scrolling row, never clipped.
                .fixedSize()
                .accessibilityIdentifier("owned.setFilter")
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: selected ? .selected : .secondary, compact: true))
            // Full label in the scrolling row, never clipped.
            .fixedSize()
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("owned.language.\(title)")
    }

    private func row(_ entry: OwnedCollection.Entry) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BindleSpacing.sm))
            : AnyLayout(HStackLayout(spacing: BindleSpacing.sm))
        return layout {
            CardThumbnail(card: entry.card).frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.card.name)
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text(([entry.card.subtitle, entry.card.language.shortLabel] + [entry.condition?.short].compactMap { $0 })
                    .joined(separator: " · "))
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Text(entry.placeSummary)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: BindleSpacing.xs) }
            priceLabel(entry.card)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func priceLabel(_ card: CardRef) -> some View {
        if prices.isLoading(card) {
            SkeletonBlock(width: 52, height: 14).skeleton(label: "Loading price")
        } else {
            let price = prices.price(for: card)
            Text(price.map { Money.format($0.marketPrice) } ?? "No price data")
                .font((price == nil ? BindleFont.meta : BindleFont.body).monospacedDigit())
                .foregroundStyle(price == nil ? BindleColor.secondaryInk : BindleColor.ink)
        }
    }
}

extension Page {
    var ownedInput: OwnedCollection.PageInput {
        OwnedCollection.PageInput(id: id, title: title, binderTitle: binder?.title, grid: grid, updatedAt: updatedAt)
    }
}
