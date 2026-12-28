import SwiftData
import SwiftUI

/// Card detail, redesigned (minimalist mocks, 2026-12): art on a quiet band,
/// name and printing, owned and wishlist, market price, pages that use the card,
/// and a sticky "Add to page" bar. The only screen that loads the high-res image (PRD Q30).
struct CardDetailView: View {
    let card: CardRef
    /// Set when opened from the card picker: "Add to page" adds to that pocket.
    var onAdd: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(\.cardCatalog) private var catalog
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }) private var binders: [Binder]

    @State private var isAddingToPage = false
    @State private var addedTo: String?
    @State private var showPriceDetails = false
    @State private var isEnlarged = false
    @State private var artist: String?
    /// Owning the card, or not any more, with Undo.
    @State private var feedback: OwnedMoveFeedback?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    titleBlock
                    CardStandingButtons(card: card, feedback: $feedback)
                    // Above the price, so a card opened from Wishlist shows its pages.
                    YourPagesWithCardSection(card: card)
                    priceRow
                    BuyButtons(card: card)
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
            AddCardToPageSheet(card: card, onCollect: collect) { pageTitle in addedTo = pageTitle }
        }
        .enlargedCard(card, isPresented: $isEnlarged)
        .ownedMoveFeedback($feedback)
        .task(id: card.id) {
            // Looking at a card counts toward the feed's personal share (PRD: ranking).
            InterestLog.standard.recordView(of: card)
            await prices.load([card])
        }
        .task(id: card.id) { artist = try? await catalog.artist(of: card) }
    }

    // MARK: Pieces

    /// Tap to see the card large (Chris, 2026-12-23). A card with no photo
    /// has nothing more to show, so it stays a picture.
    private var hero: some View {
        Button(action: enlarge) {
            CardDetailImage(card: card).frame(width: 190)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(card.detailImageURL != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.detailImageURL == nil ? "\(card.name) card, no photo yet" : "\(card.name) card image")
        .accessibilityAddTraits(card.detailImageURL == nil ? .isImage : [.isImage, .isButton])
        .accessibilityHint(card.detailImageURL == nil ? "" : "Shows the card large")
        .accessibilityAction(.default, enlarge)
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
            setLine
            if rarity != nil || binderCount > 0 {
                (Text(rarity.map { "\($0)\(binderCount > 0 ? " · " : "")" } ?? "")
                    .foregroundStyle(BindleColor.secondaryInk)
                 + Text(binderCount > 0 ? "In \(binderCount) of your binders" : "")
                    .foregroundStyle(BindleColor.ink)
                    .font(BindleFont.meta(.semibold)))
                    .font(BindleFont.meta)
                    .accessibilityIdentifier("cardDetail.binders")
            }
            if let artist {
                Text("Illustrated by \(artist)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("cardDetail.artist")
            }
            if let addedTo {
                Text("Added to \(addedTo)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("cardDetail.added")
            }
        }
    }

    /// "Base Set · 4 · English". The set opens its page, except in the card
    /// picker, where leaving the card would lose the pocket being filled.
    @ViewBuilder
    private var setLine: some View {
        let rest = (card.number.isEmpty ? "" : " · \(card.number)") + " · \(card.language == .en ? "English" : "Japanese")"
        if onAdd == nil {
            NavigationLink(value: SetPageRoute(card: card)) {
                HStack(spacing: BindleSpacing.xxs) {
                    (Text(card.setName).underline().foregroundStyle(BindleColor.ink)
                     + Text(rest).foregroundStyle(BindleColor.secondaryInk))
                        .font(.inter(.subheadline))
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.right")
                        .font(BindleIcon.chevron)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: BindleMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(card.setName + rest)
            .accessibilityHint("Opens the set")
            .accessibilityIdentifier("cardDetail.set")
        } else {
            Text(card.setName + rest)
                .font(.inter(.subheadline))
                .foregroundStyle(BindleColor.secondaryInk)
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
        .padding(.horizontal, BindleSpacing.md)
        .padding(.top, BindleSpacing.sm)
        .padding(.bottom, BindleSpacing.xs)
        // A sticky bar, like the tab bar under it: capped so it stays one
        // compact row at accessibility sizes.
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

    private func enlarge() {
        guard card.detailImageURL != nil else { return }
        withoutPresentationSlide { isEnlarged = true }
    }

    private func collect(_ slot: WantedSlot) {
        feedback = OwnedMoveFeedback(card: card, move: OwnedMoves(context: context).markOwned(slot))
    }
}
