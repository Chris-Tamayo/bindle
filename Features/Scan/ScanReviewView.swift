import SwiftData
import SwiftUI

/// Confirms a scan before anything is added (PRD K1: never auto-add): the
/// best match beside the photo, other cards it might be, a search fallback,
/// and what to do with it.
struct ScanReviewView: View {
    let result: ScanResult
    let mode: ScanMode
    let model: ScanModel
    @Binding var feedback: OwnedMoveFeedback?
    let onSearch: () -> Void
    let onRetake: () -> Void
    let onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var addingToPage = false
    @State private var wanted: [WantedSlot] = []
    @State private var confirmingPrinting: WantedSlot?
    @State private var choosingVersion = false

    private var card: CardRef? { result.best?.card }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                if let card { match(card) }
                if let slot = wanted.first {
                    Text(slot.isExactPrinting
                         ? "Wanted on \(slot.pageTitle) in \(slot.binderTitle)."
                         : "\(slot.pageTitle) wants another printing of this card.")
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityIdentifier("scanReview.wanted")
                }
                alternatives
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .task(id: card?.id) {
            guard let card else { return }
            if !result.unsureVersions.isEmpty { choosingVersion = true }
            wanted = OwnedMoves(context: context).wantedSlots(for: card)
            await prices.load([card] + result.alternatives.map(\.card))
        }
        .sheet(isPresented: $choosingVersion) {
            VersionSheet(versions: result.versions, photo: result.photo) { model.choose($0) }
        }
        .sheet(isPresented: $addingToPage) {
            if let card {
                AddCardToPageSheet(card: card, state: .owned) { _ in
                    feedback = OwnedMoveFeedback(card: card, move: OwnedMoves(context: context).cardsBecameOwned([card]))
                    finishAdding("page")
                }
            }
        }
        .confirmSheet(item: $confirmingPrinting) { slot in
            ConfirmPrompt(
                title: "Mark it owned on \(slot.pageTitle)?",
                message: "The page has \(slot.card.subtitle). The scan can't tell printings apart.",
                actions: [ConfirmAction("Mark owned") { markOwned(slot) }]
            )
        }
    }

    // MARK: Pieces

    private func match(_ card: CardRef) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BindleSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .top, spacing: BindleSpacing.sm))
        return layout {
            CardThumbnail(card: card)
                .frame(width: 150)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(card.name) card image")
                .accessibilityAddTraits(.isImage)
            VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                EyebrowLabel(result.isConfident ? "Match" : "Best guess")
                Text(card.name)
                    .font(BindleFont.title)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("scanReview.name")
                Text("\(card.setAndNumber) · \(card.language.shortLabel)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("scanReview.set")
                if let rarity = card.displayRarity {
                    Text(rarity)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                if let price = prices.price(for: card) {
                    Text(Money.format(price.marketPrice, currency: price.currency))
                        .font(BindleFont.body(.semibold).monospacedDigit())
                        .foregroundStyle(BindleColor.ink)
                        .padding(.top, BindleSpacing.xxs)
                }
                if result.versions.count > 1 {
                    textButton("Change version", id: "scanReview.version") { choosingVersion = true }
                }
                yourPhoto
                    .padding(.top, BindleSpacing.xs)
            }
        }
    }

    private var yourPhoto: some View {
        HStack(alignment: .bottom, spacing: BindleSpacing.xs) {
            Image(uiImage: result.photo)
                .resizable()
                .scaledToFit()
                .frame(width: 48)
            Text("Your photo")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        // The photo shows the card's printed text; one element says what it is.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your photo of the card")
        .accessibilityAddTraits(.isImage)
    }

    private var alternatives: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            EyebrowLabel(result.alternatives.isEmpty ? "Not this card?" : "Not this card? It might be")
            if !result.alternatives.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BindleSpacing.xs, alignment: .top),
                                         count: typeSize.isAccessibilitySize ? 2 : 3),
                          spacing: BindleSpacing.sm) {
                    ForEach(result.alternatives) { candidate in
                        Button { model.choose(candidate) } label: {
                            CardGridCell(card: candidate.card, isOwned: false, price: prices.price(for: candidate.card))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Makes this the match")
                        .accessibilityIdentifier("scanReview.alternative.\(candidate.card.providerId)")
                    }
                }
            }
            HStack(spacing: BindleSpacing.md) {
                textButton("Search for it", id: "scanReview.search", action: onSearch)
                textButton("Scan again", id: "scanReview.retake", action: onRetake)
            }
        }
    }

    /// A text link with a full 44pt target.
    private func textButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(BindleFont.body(.medium))
                .foregroundStyle(BindleColor.accent)
                .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: Actions

    @ViewBuilder
    private var actionBar: some View {
        VStack(spacing: BindleSpacing.xs) {
            switch mode {
            case .pick(let use):
                Button("Use this card") {
                    guard let card else { return }
                    model.added(to: "builder")
                    use(card)
                    onFinish()
                }
                .buttonStyle(PillButtonStyle())
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("scanReview.use")
            case .collect:
                collectActions
            }
        }
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.sm)
        .background(BindleColor.surface)
        .overlay(alignment: .top) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
        .disabled(card == nil)
    }

    @ViewBuilder
    private var collectActions: some View {
        if let slot = wanted.first {
            // A wanted pocket is waiting for this card: fill it, don't add a duplicate.
            Button {
                if slot.isExactPrinting { markOwned(slot) } else { confirmingPrinting = slot }
            } label: {
                Text("Mark owned on \(slot.pageTitle)").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            .accessibilityIdentifier("scanReview.markOwned")
            HStack(spacing: BindleSpacing.xs) {
                addToPageButton(kind: .plain)
                wishlistButton
            }
        } else {
            addToPageButton(kind: .primary)
            wishlistButton
        }
    }

    private func addToPageButton(kind: PillButtonStyle.Kind) -> some View {
        Button { addingToPage = true } label: {
            Text(kind == .primary ? "Add to a page as owned" : "Another page").frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: kind, compact: kind != .primary))
        .accessibilityIdentifier("scanReview.addToPage")
    }

    private var wishlistButton: some View {
        Button {
            guard let card else { return }
            WishlistActions(context: context).add(card)
            finishAdding("wishlist")
        } label: {
            Text("Add to wishlist").frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: .plain, compact: true))
        .accessibilityIdentifier("scanReview.wishlist")
    }

    private func markOwned(_ slot: WantedSlot) {
        guard let card else { return }
        feedback = OwnedMoveFeedback(card: card, move: OwnedMoves(context: context).markOwned(slot))
        finishAdding("wanted_pocket")
    }

    /// Counted, then back to the camera for the next card in the stack.
    private func finishAdding(_ destination: String) {
        model.added(to: destination)
        model.next()
    }
}
