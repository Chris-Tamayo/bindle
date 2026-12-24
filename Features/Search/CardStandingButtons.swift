import SwiftData
import SwiftUI

/// Card page › "Mark as owned" and "Add to wishlist" (Chris, 2026-12-24).
/// Owning applies to every page, like everywhere else. Each button shows what
/// is true now, solid when on, and tapping it again takes it back.
/// The wishlist one has the Wishlist tab's icon: a bookmark means Save.
struct CardStandingButtons: View {
    let card: CardRef
    @Binding var feedback: OwnedMoveFeedback?

    @Environment(\.modelContext) private var context
    @Environment(\.analytics) private var analytics
    @Query private var pages: [Page]
    @Query private var items: [WishlistItem]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    var body: some View {
        let standing = CardStanding(card: card, owned: OwnedSet(ownedCards), items: items, pages: pages)
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            // One above the other when large text doesn't fit side by side.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BindleSpacing.xs) { buttons(standing, wraps: false) }
                VStack(spacing: BindleSpacing.xs) { buttons(standing, wraps: true) }
            }
            if let reason = standing.wishlistReason {
                Text(reason)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cardDetail.wishlistReason")
            }
        }
    }

    @ViewBuilder
    private func buttons(_ standing: CardStanding, wraps: Bool) -> some View {
        button(standing.isOwned ? "Owned" : "Mark as owned", icon: "checkmark", isOn: standing.isOwned, wraps: wraps) {
            toggleOwned(standing)
        }
        .accessibilityHint(standing.isOwned ? "Marks it as not owned" : "Marks it owned on every page")
        .accessibilityIdentifier("cardDetail.markOwned")
        // Wanted on a page: that page decides, and the line below says so.
        if standing.offersWishlist, standing.wishlistReason == nil {
            button(standing.isAdded ? "On wishlist" : "Add to wishlist",
                   icon: AppTab.wishlist.systemImage, isOn: standing.isAdded, wraps: wraps) {
                toggleWishlist(standing)
            }
            .accessibilityHint(standing.isAdded ? "Takes it off your wishlist" : "")
            .accessibilityIdentifier("cardDetail.wishlist")
        }
    }

    private func button(_ title: String, icon: String, isOn: Bool, wraps: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: !wraps, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: isOn ? .selected : .secondary, compact: true))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private func toggleOwned(_ standing: CardStanding) {
        let moves = OwnedMoves(context: context)
        if standing.isOwned {
            feedback = OwnedMoveFeedback(card: card, move: moves.disown(card))
        } else {
            feedback = OwnedMoveFeedback(card: card, move: moves.cardsBecameOwned([card]))
            analytics.track(.slotMarkedOwned, ["from": "card"])
        }
    }

    private func toggleWishlist(_ standing: CardStanding) {
        if standing.isAdded {
            _ = OwnedMoves(context: context).removeItems(standing.addedIDs)
        } else {
            WishlistActions(context: context).add(card)
        }
    }
}
