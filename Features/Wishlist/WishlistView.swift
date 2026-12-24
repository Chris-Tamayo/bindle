import SwiftData
import SwiftUI

/// Wishlist tab: one list of every wanted card from your pages plus standalone
/// cards, with the cost to complete at the top (PRD: Wishlist and fill-in).
/// Each binder and page shows its own cost, so there are no group tabs
/// (owner, 2026-12-15); each row says where it's wanted. Clean list:
/// thumbnail left, name + set middle, price right, "No price data" never $0.
struct WishlistView: View {
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(\.analytics) private var analytics
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]
    @Query(sort: \WishlistItem.createdAt, order: .reverse) private var items: [WishlistItem]

    @AppStorage("wishlist.sort") private var sort: WishlistSort = .priceHigh
    @AppStorage("wishlist.kind") private var kind: PageKindFilter = .created
    @State private var obtaining: WishlistEntry?
    @State private var buying: CardRef?
    @State private var isAdding = false
    @State private var filter = WishlistFilter()
    @State private var openCard: CardRef?
    @State private var openPage: Page?

    var body: some View {
        let all = Wishlist.entries(pages: pages.compactMap(\.wishlistPage), items: items.compactMap(\.standalone))
        let inKind = all.filter { shownKind.includes(isSetPage: $0.isSetPage) }
        let entries = inKind.filter { filter.matches($0, prices: prices.prices) }
        let hidden = Wishlist.hiddenCount(showing: entries, of: all.filter { filter.matches($0, prices: prices.prices) })
        let sorted = Wishlist.sorted(entries, by: sort, prices: prices.prices)
        NavigationStack {
            VStack(spacing: 0) {
                // Actions on the title's row, never above it (owner, 2026-12-10).
                ScreenHeader("Wishlist") { headerActions(sorted, setNames: Array(Set(inKind.map(\.card.setName))).sorted()) }
                if all.isEmpty {
                    EmptyStateView(
                        title: "Your wishlist is empty",
                        message: "Wanted cards from your pages show up here with their cost to complete. "
                            + "You can also add cards on their own.",
                        actionTitle: "Add a card"
                    ) { isAdding = true }
                } else {
                    list(entries: sorted, hidden: hidden)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(BindleColor.background)
            .rootScreen(title: "Wishlist")
            .cardDestinations()
            .navigationDestination(item: $openCard) { CardDetailView(card: $0) }
            .navigationDestination(item: $openPage) { PageBuilderView(page: $0) }
            .sheet(isPresented: $isAdding) {
                MultiCardPicker(title: "Add to wishlist", cardsOnPage: Set(items.compactMap(\.card?.id))) { picks, _ in
                    let actions = WishlistActions(context: context)
                    for pick in picks { actions.add(pick.card) }
                }
            }
            .sheet(item: $buying) { BuySheet(card: $0) }
            .confirmSheet(item: $obtaining) { entry in
                ConfirmPrompt(title: "Got \(entry.card.name)?", actions: obtainedActions(entry))
            }
            .task(id: all.map(\.card.id)) { await prices.load(all.map(\.card)) }
            .onAppear { analytics.track(.wishlistViewed, ["entries": "\(entries.count)"]) }
        }
    }

    private func list(entries: [WishlistEntry], hidden: Int) -> some View {
        let total = Wishlist.total(entries, prices: prices.prices)
        return List {
            costToComplete(entries: entries, total: total, hidden: hidden)
            .bindleRow(vertical: BindleSpacing.sm)
            .listRowSeparator(.hidden)
            sortMenu
                .bindleRow(vertical: 0)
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
            if entries.isEmpty, !filter.isActive {
                Text(shownKind == .masterSets ? "No cards left to get for your master sets." : "No wanted cards on your own pages.")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .bindleRow()
                    .listRowSeparator(.hidden)
                    .accessibilityIdentifier("wishlist.noneOfKind")
            }
            ForEach(entries) { entry in
                row(entry).bindleRow()
            }
        }
        .bindleList()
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
                if let location = entry.location {
                    Text(location)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer() }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: BindleSpacing.xxs) {
                priceLabel(entry.card)
                Button("Buy") { buying = entry.card }
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.background)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    // Solid black (owner, 2026-12-12: the blue didn't look good).
                    .background(Rectangle().fill(BindleColor.ink))
                    .frame(minHeight: BindleMetrics.minTapTarget)
                    .contentShape(Rectangle())
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("wishlist.buy.\(entry.card.name)")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { openCard = entry.card }
        .contextMenu {
            if let page = page(of: entry) {
                Button("Open page", systemImage: "square.grid.3x3") { openPage = page }
            }
            Button("Got it", systemImage: "checkmark") { obtaining = entry }
            Button("Buy", systemImage: "cart") { buying = entry.card }
        }
        .swipeActions(edge: .trailing) {
            Button("Got it") { obtaining = entry }.tint(BindleColor.accent)
            Button("Buy") { buying = entry.card }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction { openCard = entry.card }
        .accessibilityAction(named: "Mark obtained") { obtaining = entry }
        .accessibilityAction(named: "Buy") { buying = entry.card }
        .accessibilityIdentifier("wishlist.entry.\(entry.card.name)")
    }

    /// A row opens its card, which lists the pages it's on (Chris, 2026-12-24).
    /// Holding the row still goes straight to the page that wants it.
    private func page(of entry: WishlistEntry) -> Page? {
        guard case .slot(let pageID, _) = entry.source else { return nil }
        return pages.first { $0.id == pageID }
    }

    private func obtainedActions(_ entry: WishlistEntry) -> [ConfirmAction] {
        let actions = WishlistActions(context: context)
        let matches = actions.matchingSlotCount(for: entry.card)
        var choices: [ConfirmAction] = []
        choices.append(ConfirmAction(matches > 1 ? "Mark owned in \(matches) pockets" : "Mark owned") {
            actions.markObtained(entry)
            analytics.track(.slotMarkedOwned, ["from": "wishlist", "count": "\(matches)"])
        })
        if case .standalone = entry.source {
            choices.append(ConfirmAction("Remove from wishlist") { actions.remove(entry) })
        }
        choices.append(ConfirmAction("Buy this card") { buying = entry.card })
        return choices
    }

    @ViewBuilder
    private func headerActions(_ entries: [WishlistEntry], setNames: [String]) -> some View {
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
            ShareLink(item: Wishlist.checklist(entries, prices: prices.prices)) {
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
        WishlistPage(id: id, title: title, binderTitle: binder?.title ?? "Drafts", grid: grid, updatedAt: updatedAt,
                     isSetPage: isSetPage)
    }
}

extension WishlistItem {
    var standalone: WishlistStandalone? {
        card.map { WishlistStandalone(id: id, card: $0, createdAt: createdAt) }
    }
}

/// Price pieces, kept out of the main body to stay within the type length limit.
extension WishlistView {
    /// Only when you have both kinds; a card added on its own counts as yours.
    private var showsKinds: Bool {
        PageKindFilter.isNeeded(
            hasCreated: !items.isEmpty || pages.contains { !$0.isSetPage }, hasSetPages: pages.contains(where: \.isSetPage)
        )
    }

    private var shownKind: PageKindFilter { showsKinds ? kind : .all }

    /// A big light figure, like Squarespace's money screens; no card around it.
    private func costToComplete(entries: [WishlistEntry], total: (amount: Decimal, priced: Int), hidden: Int) -> some View {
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
            let count = Wishlist.cardCount(entries)
            let cards = "\(count) card\(count == 1 ? "" : "s")"
            Text(total.priced > 0 && total.priced < count
                 ? "\(cards) · based on \(total.priced) with prices"
                 : cards)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
            if hidden > 0 {
                Text("\(hidden) more \(shownKind == .masterSets ? "on your own designs" : "in your master sets")")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("wishlist.hidden")
            }
        }
    }

    /// One list, so the sort sits in plain sight above it rather than in the
    /// options menu: price, set, binder, page or recently added. With master
    /// sets, it also picks which wanted cards show (Chris, 2026-12-24).
    private var sortMenu: some View {
        Menu {
            if showsKinds {
                Section("Show") {
                    Picker("Show", selection: $kind) {
                        ForEach(PageKindFilter.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            Section("Sort") {
                Picker("Sort", selection: $sort) {
                    ForEach(WishlistSort.allCases) { Text($0.title).tag($0) }
                }
            }
        } label: {
            Label(showsKinds ? "\(kind.title) · \(sort.title)" : "Sort: \(sort.title)", systemImage: "arrow.up.arrow.down")
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.ink)
                .frame(minHeight: BindleMetrics.minTapTarget)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel((showsKinds ? "Showing \(kind.title), " : "") + "Sort by \(sort.title)")
        .accessibilityIdentifier("wishlist.sort")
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
