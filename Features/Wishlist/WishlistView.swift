import SwiftData
import SwiftUI

/// Wishlist tab: every wanted card from your pages plus standalone cards,
/// grouped, with cost to complete (PRD: Wishlist and fill-in). Clean list:
/// thumbnail left, name + set middle, price right, "No price data" never $0.
struct WishlistView: View {
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(\.analytics) private var analytics
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]
    @Query(sort: \WishlistItem.createdAt, order: .reverse) private var items: [WishlistItem]

    @AppStorage("wishlist.grouping") private var grouping: WishlistGrouping = .page
    @AppStorage("wishlist.sort") private var sort: WishlistSort = .priceHigh
    @State private var obtaining: WishlistEntry?
    @State private var buying: CardRef?
    @State private var isAdding = false
    @State private var filter = WishlistFilter()
    @State private var openPage: Page?

    var body: some View {
        let all = Wishlist.entries(pages: pages.compactMap(\.wishlistPage), items: items.compactMap(\.standalone))
        let entries = all.filter { filter.matches($0, prices: prices.prices) }
        let groups = Wishlist.groups(entries, by: grouping, sort: sort, prices: prices.prices)
        NavigationStack {
            Group {
                if all.isEmpty {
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
            .toolbar { toolbar(groups, setNames: Array(Set(all.map(\.card.setName))).sorted()) }
            .navigationDestination(item: $openPage) { PageBuilderView(page: $0) }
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
            .task(id: all.map(\.card.id)) { await prices.load(all.map(\.card)) }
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
            if filter.isActive {
                Section {
                    HStack {
                        Text(entries.isEmpty ? "No cards match \(filter.summary)" : "Filtered: \(filter.summary)")
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                        Spacer()
                        Button("Clear") { filter = WishlistFilter() }
                            .font(BindleFont.meta.weight(.semibold))
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("wishlist.clearFilters")
                    }
                }
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        row(entry)
                    }
                } header: {
                    stacking(spacing: BindleSpacing.xxs) {
                        Text(group.title).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        if !typeSize.isAccessibilitySize { Spacer() }
                        Text(group.totalLabel).monospacedDigit()
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    /// Side by side normally; stacked at accessibility text sizes, where a
    /// three-column row splits card names mid-word.
    private func stacking(spacing: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(spacing: spacing))
        return layout(content)
    }

    private func row(_ entry: WishlistEntry) -> some View {
        stacking(spacing: BindleSpacing.sm) {
            CardThumbnail(card: entry.card).frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.card.name)
                    .font(BindleFont.body.weight(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text("\(entry.card.subtitle) · \(entry.card.language.shortLabel)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if let page = entry.pageTitle {
                    Text(page).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer() }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: BindleSpacing.xxs) {
                Text(prices.price(for: entry.card).map { Money.format($0.marketPrice) } ?? "No price data")
                    .font((prices.price(for: entry.card) == nil ? BindleFont.meta : BindleFont.body).monospacedDigit())
                    .foregroundStyle(prices.price(for: entry.card) == nil ? BindleColor.secondaryInk : BindleColor.ink)
                Button("Buy") { buying = entry.card }
                    .font(BindleFont.meta.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 30)
                    .background(Capsule().strokeBorder(BindleColor.hairline))
                    .frame(minHeight: BindleMetrics.minTapTarget)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("wishlist.buy.\(entry.card.name)")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { open(entry) }
        .contextMenu {
            Button("Got it", systemImage: "checkmark") { obtaining = entry }
            Button("Buy", systemImage: "cart") { buying = entry.card }
        }
        .swipeActions(edge: .trailing) {
            Button("Got it") { obtaining = entry }.tint(BindleColor.accent)
            Button("Buy") { buying = entry.card }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction { open(entry) }
        .accessibilityAction(named: "Mark obtained") { obtaining = entry }
        .accessibilityAction(named: "Buy") { buying = entry.card }
        .accessibilityIdentifier("wishlist.entry.\(entry.card.name)")
    }

    /// A wanted pocket opens its page; a standalone card asks whether you got it.
    private func open(_ entry: WishlistEntry) {
        if case .slot(let pageID, _) = entry.source, let page = pages.first(where: { $0.id == pageID }) {
            openPage = page
        } else {
            obtaining = entry
        }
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
    private func toolbar(_ groups: [WishlistGroup], setNames: [String]) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Section("Filter") {
                    Picker("Language", selection: $filter.language) {
                        Text("Any language").tag(CardLanguage?.none)
                        ForEach(CardLanguage.allCases) { Text($0.shortLabel).tag(CardLanguage?.some($0)) }
                    }
                    Picker("Set", selection: $filter.setName) {
                        Text("Any set").tag(String?.none)
                        ForEach(setNames, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    Picker("Price", selection: $filter.price) {
                        ForEach(WishlistPriceRange.allCases) { Text($0.title).tag($0) }
                    }
                }
                // Submenus, so each shows its name: inline, both lists read
                // Set, Binder, Page with no title.
                Picker("Group by", selection: $grouping) {
                    ForEach(WishlistGrouping.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                Picker("Sort", selection: $sort) {
                    ForEach(WishlistSort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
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
    /// Draft pages count too, under "Drafts" (PRD v1.4 N).
    var wishlistPage: WishlistPage? {
        WishlistPage(id: id, title: title, binderTitle: binder?.title ?? "Drafts", grid: grid, updatedAt: updatedAt)
    }
}

extension WishlistItem {
    var standalone: WishlistStandalone? {
        card.map { WishlistStandalone(id: id, card: $0, createdAt: createdAt) }
    }
}
