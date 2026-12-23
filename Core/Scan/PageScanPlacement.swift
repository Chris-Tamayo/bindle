import Foundation

/// Where a page scan's cards land on the page the user picked. Pure, so
/// tests can check it.
enum PageScanPlacement {
    struct Placed: Equatable {
        let pocket: Int
        let card: CardRef
    }

    struct Result: Equatable {
        var grid: PageGrid
        /// Each card that went in, and its pocket, in the order given.
        var placed: [Placed] = []
        /// Cards that found no pocket (the page is full).
        var skipped: [CardRef] = []
    }

    /// Adds each card as owned. A pocket already wanting the same card is
    /// marked owned; otherwise the card keeps its scanned pocket when that's
    /// empty, else takes the first empty one.
    static func place(_ picks: [(pocket: Int, card: CardRef)], on grid: PageGrid) -> Result {
        var result = Result(grid: grid)
        for pick in picks {
            let slots = result.grid.slots
            if let wanted = slots.indices.first(where: { slots[$0].state == .wanted && slots[$0].card?.id == pick.card.id }) {
                result.grid.markOwned(at: wanted)
                result.placed.append(Placed(pocket: wanted, card: pick.card))
            } else if slots.indices.contains(pick.pocket), slots[pick.pocket].isEmpty {
                result.grid.setCard(pick.card, at: pick.pocket, state: .owned)
                result.placed.append(Placed(pocket: pick.pocket, card: pick.card))
            } else if let empty = slots.indices.first(where: { slots[$0].isEmpty }) {
                result.grid.setCard(pick.card, at: empty, state: .owned)
                result.placed.append(Placed(pocket: empty, card: pick.card))
            } else {
                result.skipped.append(pick.card)
            }
        }
        return result
    }

    /// A blank page as the scan saw it: each card in the pocket it was in. All
    /// owned, or with `marksOwned` off, only the ones you own already.
    static func fill(_ picks: [(pocket: Int, card: CardRef)], layout: PageLayout, marksOwned: Bool, owned: OwnedSet) -> PageGrid {
        var grid = PageGrid(layout: layout)
        for pick in picks {
            grid.setCard(pick.card, at: pick.pocket, state: marksOwned || owned.covers(pick.card) ? .owned : .wanted)
        }
        return grid
    }
}
