import SwiftData
import SwiftUI

/// Card detail, redesigned (minimalist mocks, 2026-12): art on a quiet band,
/// name and printing, market price, pages that use the card, and a sticky
/// "Add to page" bar. The only screen that loads the high-res image (PRD Q30).
struct CardDetailView: View {
    let card: CardRef
    /// Set when opened from the card picker: "Add to page" adds to that pocket.
    var onAdd: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }) private var binders: [Binder]
    @Query private var wishlistItems: [WishlistItem]

    @State private var isAddingToPage = false
    @State private var addedTo: String?
    @State private var showPriceDetails = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    titleBlock
                    if onAdd == nil {
                        // A whole set in order, from the card's set (owner, 2026-12-12).
                        StartMasterSetButton(card: card, source: "card")
                    }
                    priceRow
                    BuyButtons(card: card)
                    YourPagesWithCardSection(card: card)
                    PagesWithCardSection(card: card)
                }
                .padding(.horizontal, BindleSpacing.md)
                .padding(.top, BindleSpacing.md)
                .padding(.bottom, BindleSpacing.lg)
            }
        }
        .background(BindleColor.background)
        .navigationTitle("")
        .plainBackButton()
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(BindleColor.well, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: "\(card.name) · \(card.subtitle) on \(AppBrand.name)") {
                    HeaderIcon(systemImage: "square.and.arrow.up")
                }
                .accessibilityLabel("Share card")
            }
            .plainToolbarItem()
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .sheet(isPresented: $isAddingToPage) {
            AddCardToPageSheet(card: card) { pageTitle in addedTo = pageTitle }
        }
        .task(id: card.id) {
            // Looking at a card counts toward the feed's personal share (PRD: ranking).
            InterestLog.standard.recordView(of: card)
            await prices.load([card])
        }
    }

    // MARK: Pieces

    private var hero: some View {
        ZStack {
            CardThumbnail(card: card)
            if let url = card.detailImageURL {
                CachedImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFit()
                            .clipShape(CardShape())
                    }
                }
            }
        }
        .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
        .frame(width: 190)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.detailImageURL == nil ? "\(card.name) card, no photo yet" : "\(card.name) card image")
        .accessibilityIdentifier(card.detailImageURL == nil ? "cardDetail.noPhoto" : "cardDetail.image")
        .frame(maxWidth: .infinity)
        .padding(.vertical, BindleSpacing.md)
        .background(BindleColor.well)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.name)
                .font(.inter(.title2, .bold))
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text("\(card.setAndNumber) · \(card.language == .en ? "English" : "Japanese")")
                .font(.inter(.subheadline))
                .foregroundStyle(BindleColor.secondaryInk)
            if rarity != nil || binderCount > 0 {
                (Text(rarity.map { "\($0)\(binderCount > 0 ? " · " : "")" } ?? "")
                    .foregroundStyle(BindleColor.secondaryInk)
                 + Text(binderCount > 0 ? "In \(binderCount) of your binders" : "")
                    .foregroundStyle(BindleColor.ink)
                    .font(BindleFont.meta(.semibold)))
                    .font(BindleFont.meta)
                    .accessibilityIdentifier("cardDetail.binders")
            }
            if let addedTo {
                Text("Added to \(addedTo) as wanted")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("cardDetail.added")
            }
        }
    }

    private var priceRow: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showPriceDetails.toggle() }
            } label: {
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Market price")
                            .font(.inter(.caption))
                            .foregroundStyle(BindleColor.secondaryInk)
                        if let price = prices.price(for: card) {
                            Text(Money.format(price.marketPrice, currency: price.currency))
                                .font(.inter(.title2, .semibold).monospacedDigit())
                                .foregroundStyle(BindleColor.ink)
                                .accessibilityIdentifier("cardDetail.price")
                        } else {
                            Text("No price data")
                                .font(BindleFont.body)
                                .foregroundStyle(BindleColor.secondaryInk)
                                .accessibilityIdentifier("price.none")
                        }
                    }
                    Spacer()
                    Text(showPriceDetails ? "Hide details" : "Details")
                        .font(BindleFont.meta(.medium))
                        .foregroundStyle(BindleColor.accent)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows every price source and variant")
            if showPriceDetails {
                CardPriceSection(card: card)
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
        .overlay(alignment: .bottom) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button {
                if let onAdd { onAdd() } else { isAddingToPage = true }
            } label: {
                Label("Add to page", systemImage: "plus")
                    .font(.inter(.body, .semibold))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(BindleColor.onAccent)
                    .background(Rectangle().fill(BindleColor.accentFill))
                    .overlay(Rectangle().strokeBorder(BindleColor.actionBorder, lineWidth: BindleMetrics.hairlineWidth))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cardDetail.add")

            Button(action: toggleWishlist) {
                Image(systemName: isWishlisted ? "bookmark.fill" : "bookmark")
                    .font(BindleIcon.row)
                    .foregroundStyle(BindleColor.ink)
                    .frame(width: 50, height: 50)
                    .background(Rectangle().fill(BindleColor.surface))
                    .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isWishlisted ? "Remove from wishlist" : "Add to wishlist")
            .accessibilityIdentifier("cardDetail.wishlist")
        }
        .padding(.horizontal, BindleSpacing.md)
        .padding(.top, BindleSpacing.sm)
        .padding(.bottom, BindleSpacing.xs)
        // A sticky bar, like the tab bar under it: capped so it stays one
        // compact row and the bookmark fits its circle at accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(.bar)
        .overlay(alignment: .top) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
    }

    // MARK: State

    private var rarity: String? { card.displayRarity }

    /// Binders with this exact printing on any page.
    private var binderCount: Int {
        binders.filter { binder in binder.pages.contains { $0.grid.cards.contains { $0.id == card.id } } }.count
    }

    private var isWishlisted: Bool {
        wishlistItems.contains { $0.card?.id == card.id }
    }

    private func toggleWishlist() {
        if isWishlisted {
            for item in wishlistItems where item.card?.id == card.id { context.delete(item) }
            BinderStore(context: context).persist()
        } else {
            WishlistActions(context: context).add(card)
        }
    }
}

/// "Add to page" from search: pick an editable binder's page; the card goes
/// into its first empty pocket as wanted (or owned, from a scan).
struct AddCardToPageSheet: View {
    let card: CardRef
    /// Wanted from search; owned from a scan of a card in hand.
    var state: SlotState = .wanted
    var onAdded: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder) private var binders: [Binder]
    @State private var fullPage: String?
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            List {
                if editableBinders.isEmpty {
                    Text("Make a binder first, in the Binders tab.")
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                ForEach(editableBinders) { binder in
                    Section(binder.title) {
                        ForEach(binder.orderedPages) { page in
                            Button { add(to: page) } label: {
                                HStack(spacing: BindleSpacing.sm) {
                                    PagePreview(grid: page.grid).frame(width: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(page.title).foregroundStyle(BindleColor.ink)
                                        Text(freeLabel(page.grid))
                                            .font(BindleFont.meta)
                                            .foregroundStyle(BindleColor.secondaryInk)
                                    }
                                }
                            }
                            .disabled(page.grid.slots.allSatisfy { !$0.isEmpty })
                            .accessibilityIdentifier("addToPage.\(page.title)")
                        }
                        Button("New page in \(binder.title)", systemImage: "plus") {
                            guard BinderAccess(binders: binders, isPro: pro.isPro).canAddPages(to: binder) else {
                                showPaywall = true
                                return
                            }
                            let page = BinderStore(context: context).addPage(to: binder)
                            analytics.track(.pageCreated)
                            add(to: page)
                        }
                    }
                }
            }
            .navigationTitle("Add to page")
            .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
            }
        }
        .presentationDetents([.medium, .large])
        // A half-height sheet is see-through glass on iOS 26, so the blue
        // Add to page button behind it bled into the rows. Keep it solid.
        .presentationBackground(BindleColor.background)
    }

    private var editableBinders: [Binder] {
        let access = BinderAccess(binders: binders, isPro: pro.isPro)
        return binders.filter { !access.isReadOnly($0) }
    }

    private func freeLabel(_ grid: PageGrid) -> String {
        let free = grid.slots.filter(\.isEmpty).count
        return free == 0 ? "Full" : "\(free) empty pocket\(free == 1 ? "" : "s")"
    }

    private func add(to page: Page) {
        var grid = page.grid
        guard let index = grid.slots.firstIndex(where: \.isEmpty) else { return }
        grid.setCard(card, at: index, state: state)
        page.grid = grid
        BinderStore(context: context).persist()
        onAdded(page.title)
        dismiss()
    }
}
