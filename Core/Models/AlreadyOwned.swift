import Foundation

/// Cards you already own go into a copied page as owned (Chris, 2026-12-23),
/// matched by exact printing. The rest start as wanted, whatever the creator owned.
enum AlreadyOwned {
    /// The printings owned in any pocket of these pages.
    static func printings(in grids: [PageGrid]) -> Set<String> {
        Set(grids.flatMap(\.slots).filter { $0.state == .owned }.compactMap { $0.card?.printingKey })
    }

    /// Said before copying someone else's page or binder.
    static func note(for grids: [PageGrid], owning printings: Set<String>) -> String {
        let cards = grids.flatMap(\.cards)
        let owned = cards.filter { printings.contains($0.printingKey) }.count
        switch owned {
        case 0:
            return "You don't own any of these cards yet, so they all start as wanted."
        case cards.count:
            return owned == 1 ? "You own this card, so it'll be marked owned."
                : "You own all \(owned) cards, so they'll all be marked owned."
        default:
            return "You own \(owned) of these \(cards.count) cards, so \(owned == 1 ? "it'll" : "they'll") be marked owned. "
                + "The rest start as wanted."
        }
    }
}

extension PageGrid {
    /// Someone else's page as it lands in your binder: your cards owned, the rest wanted.
    func savedCopy(owning printings: Set<String>) -> PageGrid {
        var copy = savedCopy()
        for index in copy.slots.indices {
            if let card = copy.slots[index].card, printings.contains(card.printingKey) { copy.markOwned(at: index) }
        }
        return copy
    }
}

extension Page {
    /// Marks your cards on a copy the server made, which starts all wanted.
    func markAlreadyOwned(_ printings: Set<String>) {
        let marked = grid.savedCopy(owning: printings)
        if marked != grid { grid = marked }
    }
}
