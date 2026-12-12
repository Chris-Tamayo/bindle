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

    @AppStorage("wishlist.grouping") private var grouping: WishlistGrouping = .binder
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
            VStack(spacing: 0) {
                // Actions on the title's row, never above it (owner, 2026-12-10).
                ScreenHeader("Wishlist") { headerActions(groups, setNames: Array(Set(all.map(\.card.setName))).sorted()) }
                if all.isEmpty {
                    EmptyStateView(
                        title: "Your wishlist is empty",
                        message: "Wanted cards from your pages show up here with their cost to complete. "
                            + "You can also add cards on their own.",
                        actionTitle: "Add a card"
                    ) { isAdding = true }
                } else {
                    UnderlineTabs(options: WishlistGrouping.allCases, selection: $grouping, title: \.title,
                                  identifier: "wishlist.grouping")
                        .padding(.horizontal, BindleSpacing.pageMargin)
                    list(entries: entries, groups: groups)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(BindleColor.background)
            .rootScreen(title: "Wishlist")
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
            costToComplete(entries: entries, total: total)
            .bindleRow(vertical: BindleSpacing.sm)
            .listRowSeparator(.hidden)
            if filter.isActive {
                HStack {
                    Text(entries.isEmpty ? "No cards match \(filter.summary)" : "Filtered: \(filter.summary)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    Spacer()
                    Button("Clear") { filter = WishlistFilter() }
                        .font(BindleFont.meta(.semibold))
                        .foregroundStyle(BindleColor.ink)
                        .underline()
                        .frame(minHeight: BindleMetrics.minTapTarget)
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("wishlist.clearFilters")
                }
                .bindleRow(vertical: 0)
                .listRowSeparator(.hidden)
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        row(entry).bindleRow()
                    }
                } header: {
                    // One list needs no "All cards" label over it.
                    if grouping != .all { groupHeader(group) }
                }
            }
        }
        .bindleList()
    }

    /// Eyebrow title and the group's total, on the page background.
    private func groupHeader(_ group: WishlistGroup) -> some View {
        stacking(spacing: BindleSpacing.xxs) {
            EyebrowLabel(group.title).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            if !typeSize.isAccessibilitySize { Spacer(minLength: BindleSpacing.xs) }
            // Rows already say "No price data"; the header only shows a real total.
            if group.priced > 0 {
                Text(group.totalLabel)
                    .font(BindleFont.eyebrow.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
        .padding(.top, BindleSpacing.md)
        .padding(.bottom, BindleSpacing.xxs)
        .padding(.horizontal, BindleSpacing.pageMargin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BindleColor.background)
        .listRowInsets(EdgeInsets())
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
                    .font(BindleFont.body(.semibold))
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
                priceLabel(entry.card)
                Button("Buy") { buying = entry.card }
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.onAccent)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    .background(Rectangle().fill(BindleColor.accentFill))
                    .overlay(Rectangle().strokeBorder(BindleColor.actionBorder, lineWidth: BindleMetrics.hairlineWidth))
                    .frame(minHeight: BindleMetrics.minTapTarget)
                    .contentShape(Rectangle())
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

    @ViewBuilder
    private func headerActions(_ groups: [WishlistGroup], setNames: [String]) -> some View {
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
            Picker("Sort", selection: $sort) {
                ForEach(WishlistSort.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            ShareLink(item: Wishlist.checklist(groups, prices: prices.prices)) {
                Label("Share checklist", systemImage: "square.and.arrow.up")
            }
        } label: {
            HeaderIcon(systemImage: "line.3.horizontal.decrease")
        }
        .accessibilityLabel("Wishlist options")
        .accessibilityIdentifier("wishlist.options")
        HeaderIconButton("Add a card", systemImage: "plus") { isAdding = true }
            .accessibilityIdentifier("wishlist.add")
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

/// Price pieces, kept out of the main body to stay within the type length limit.
extension WishlistView {
    /// A big light figure, like Squarespace's money screens; no card around it.
    private func costToComplete(entries: [WishlistEntry], total: (amount: Decimal, priced: Int)) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            EyebrowLabel("Cost to complete")
            if total.priced == 0, entries.contains(where: { prices.isLoading($0.card) }) {
                SkeletonBlock(width: 160, height: 34).skeleton(label: "Loading cost to complete")
                    .padding(.vertical, BindleSpacing.xxs)
            } else {
                Text(total.priced > 0 ? Money.format(total.amount) : "No price data yet")
                    .font(total.priced > 0 ? BindleFont.display : BindleFont.title)
                    .tracking(total.priced > 0 ? BindleFont.screenTitleTracking : 0)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityLabel(total.priced > 0 ? "\(Money.format(total.amount)) to complete" : "No price data yet")
                    .accessibilityIdentifier("wishlist.total")
            }
            let cards = "\(entries.count) card\(entries.count == 1 ? "" : "s")"
            Text(total.priced > 0 && total.priced < entries.count
                 ? "\(cards) · based on \(total.priced) with prices"
                 : cards)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        }
    }

    /// The market price, a skeleton while it loads, or "No price data".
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
