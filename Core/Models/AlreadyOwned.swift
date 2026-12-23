import Foundation

/// Cards you already own go into a copied page as owned (Chris, 2026-12-23).
/// The rest start as wanted, whatever the creator owned.
enum AlreadyOwned {
    /// The printings owned in any pocket of these pages.
    static func printings(in grids: [PageGrid]) -> Set<String> {
        Set(grids.flatMap(\.slots).filter { $0.state == .owned }.compactMap { $0.card?.printingKey })
    }

    /// Said before copying someone else's page or binder.
    static func note(for grids: [PageGrid], owning owned: OwnedSet) -> String {
        let cards = grids.flatMap(\.cards)
        let count = cards.filter(owned.covers).count
        switch count {
        case 0:
            return "You don't own any of these cards yet, so they all start as wanted."
        case cards.count:
            return count == 1 ? "You own this card, so it'll be marked owned."
                : "You own all \(count) cards, so they'll all be marked owned."
        default:
            return "You own \(count) of these \(cards.count) cards, so \(count == 1 ? "it'll" : "they'll") be marked owned. "
                + "The rest start as wanted."
        }
    }
}
