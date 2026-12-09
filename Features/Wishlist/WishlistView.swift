import SwiftData
import SwiftUI

/// Wishlist tab: every wanted card from your pages plus standalone cards,
/// grouped, with cost to complete (PRD: Wishlist and fill-in). Clean list:
/// thumbnail left, name + set middle, price right, "No price data" never $0.
struct WishlistView: View {
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(\.analytics) private var analytics
    @Query private var pages: [Page]
    @Query(sort: \WishlistItem.createdAt, order: .reverse) private var items: [WishlistItem]

    @AppStorage("wishlist.grouping") private var grouping: WishlistGrouping = .page
    @AppStorage("wishlist.sort") private var sort: WishlistSort = .priceHigh
    @State private var obtaining: WishlistEntry?
    @State private var buying: CardRef?
    @State private var isAdding = false

    var body: some View {
        let entries = Wishlist.entries(pages: pages.compactMap(\.wishlistPage), items: items.compactMap(\.standalone))
        let groups = Wishlist.groups(entries, by: grouping, sort: sort, prices: prices.prices)
        NavigationStack {
            Group {
                if entries.isEmpty {
                    EmptyStateView(
                        title: "Your wishlist is empty",
                        message: "Wanted cards from your pages show up here with their cost to complete. "
                            + "You can also add cards on their own.",
                        actionTitle: "Add a card"
                    ) { isAdding = true }
                } else {
                    list(entries: entries, groups: groups)
                }
            }
            .background(BindleColor.background)
            .navigationTitle("Wishlist")
            .toolbar { toolbar(groups) }
            .sheet(isPresented: $isAdding) {
                MultiCardPicker(title: "Add to wishlist", cardsOnPage: Set(items.compactMap(\.card?.id))) { picks, _ in
                    let actions = WishlistActions(context: context)
                    for pick in picks { actions.add(pick.card) }
                }
            }
            .sheet(item: $buying) { BuySheet(card: $0) }
            .confirmationDialog(
                obtaining.map { "Got \($0.card.name)?" } ?? "",
                isPresented: Binding(get: { obtaining != nil }, set: { if !$0 { obtaining = nil } }),
                titleVisibility: .visible,
                presenting: obtaining
            ) { entry in
                obtainedActions(entry)
            }
            .task(id: entries.map(\.card.id)) { await prices.load(entries.map(\.card)) }
            .onAppear { analytics.track(.wishlistViewed, ["entries": "\(entries.count)"]) }
        }
    }

    private func list(entries: [WishlistEntry], groups: [WishlistGroup]) -> some View {
        let total = Wishlist.total(entries, prices: prices.prices)
        return List {
            Section {
                VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                    Text(total.priced > 0 ? "\(Money.format(total.amount)) to complete" : "No price data yet")
                        .font(BindleFont.title.monospacedDigit())
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityIdentifier("wishlist.total")
                    let cards = "\(entries.count) card\(entries.count == 1 ? "" : "s")"
                    Text(total.priced > 0 && total.priced < entries.count
                         ? "\(cards) · based on \(total.priced) with prices"
                         : cards)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        row(entry)
                    }
                } header: {
                    HStack {
                        Text(group.title).lineLimit(1)
                        Spacer()
                        Text(group.totalLabel).monospacedDigit()
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func row(_ entry: WishlistEntry) -> some View {
        HStack(spacing: BindleSpacing.sm) {
            CardThumbnail(card: entry.card).frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.card.name)
                    .font(BindleFont.body.weight(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text("\(entry.card.subtitle) · \(entry.card.language.shortLabel)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                if let page = entry.pageTitle {
                    Text(page).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                }
            }
            Spacer()
            Text(prices.price(for: entry.card).map { Money.format($0.marketPrice) } ?? "No price data")
                .font((prices.price(for: entry.card) == nil ? BindleFont.meta : BindleFont.body).monospacedDigit())
                .foregroundStyle(prices.price(for: entry.card) == nil ? BindleColor.secondaryInk : BindleColor.ink)
        }
        .contentShape(Rectangle())
        .onTapGesture { obtaining = entry }
        .swipeActions(edge: .trailing) {
            Button("Got it") { obtaining = entry }.tint(BindleColor.accent)
            Button("Buy") { buying = entry.card }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Mark obtained") { obtaining = entry }
        .accessibilityAction(named: "Buy") { buying = entry.card }
        .accessibilityIdentifier("wishlist.entry.\(entry.card.name)")
    }

    @ViewBuilder
    private func obtainedActions(_ entry: WishlistEntry) -> some View {
        let actions = WishlistActions(context: context)
        let matches = actions.matchingSlotCount(for: entry.card)
        switch entry.source {
        case .slot:
            Button(entry.pageTitle.map { "Mark owned on \($0)" } ?? "Mark owned on this page") {
                actions.markObtained(entry, everywhere: false)
                analytics.track(.slotMarkedOwned, ["from": "wishlist"])
            }
        case .standalone:
            Button("Remove from wishlist") { actions.markObtained(entry, everywhere: false) }
        }
        if matches > 1 || (matches == 1 && entry.pageTitle == nil) {
            Button("Mark all \(matches) matching pockets owned") {
                actions.markObtained(entry, everywhere: true)
                analytics.track(.slotMarkedOwned, ["from": "wishlist", "count": "\(matches)"])
            }
        }
        Button("Buy this card") { buying = entry.card }
        Button("Cancel", role: .cancel) {}
    }

    @ToolbarContentBuilder
    private func toolbar(_ groups: [WishlistGroup]) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("Group by", selection: $grouping) {
                    ForEach(WishlistGrouping.allCases) { Text($0.title).tag($0) }
                }
                Picker("Sort", selection: $sort) {
                    ForEach(WishlistSort.allCases) { Text($0.title).tag($0) }
                }
                ShareLink(item: Wishlist.checklist(groups, prices: prices.prices)) {
                    Label("Share checklist", systemImage: "square.and.arrow.up")
                }
            } label: {
                Label("Wishlist options", systemImage: "line.3.horizontal.decrease.circle")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button { isAdding = true } label: { Label("Add a card", systemImage: "plus") }
                .accessibilityIdentifier("wishlist.add")
        }
    }
}

extension Page {
    var wishlistPage: WishlistPage? {
        guard let binder else { return nil }
        return WishlistPage(id: id, title: title, binderTitle: binder.title, grid: grid, updatedAt: updatedAt)
    }
}

extension WishlistItem {
    var standalone: WishlistStandalone? {
        card.map { WishlistStandalone(id: id, card: $0, createdAt: createdAt) }
    }
}
