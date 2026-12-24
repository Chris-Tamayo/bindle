import Foundation

/// Where a card stands with you, for "Mark as owned" and "Add to wishlist" on
/// the card page (Chris, 2026-12-24).
struct CardStanding: Equatable {
    /// The same rule as the owned marks on pages (`OwnedSet.covers`).
    let isOwned: Bool
    /// Wishlist items for this card, added on its own rather than by a page.
    let addedIDs: [UUID]
    /// Titles of your own pages that want it, which puts it on the wishlist.
    /// A master set wants every card in the set, so it doesn't count: you can
    /// still single a card out.
    let wantedOn: [String]

    init(card: CardRef, owned: OwnedSet, items: [WishlistItem], pages: [Page]) {
        // A card with no printing named stands for all of them.
        func matches(_ other: CardRef) -> Bool {
            other.printingKey == card.printingKey || (card.variant == nil && other.id == card.id)
        }
        isOwned = owned.covers(card)
        addedIDs = items.filter { $0.card.map(matches) == true }.map(\.id)
        wantedOn = pages.filter { page in
            !page.isSetPage && page.grid.slots.contains { $0.state == .wanted && $0.card.map(matches) == true }
        }.map(\.title)
    }

    var isAdded: Bool { !addedIDs.isEmpty }
    var isOnWishlist: Bool { isAdded || !wantedOn.isEmpty }
    /// A card you own isn't one you want. One that was added anyway can still come off.
    var offersWishlist: Bool { !isOwned || isAdded }

    /// Why the wishlist has a card you didn't add yourself.
    var wishlistReason: String? {
        guard !isOwned, !isAdded, let first = wantedOn.first else { return nil }
        return "On your wishlist because it's wanted on " + (wantedOn.count == 1 ? first : "\(wantedOn.count) of your pages")
    }
}
