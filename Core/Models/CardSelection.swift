import Foundation

/// Where a card was picked from in the multi-select picker (PRD v1.4 A, I).
enum PickerSource: String, CaseIterable, Identifiable, Sendable {
    case search, owned, wishlist, all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .search: "Search"
        case .owned: "Owned"
        case .wishlist: "Wishlist"
        case .all: "All cards"
        }
    }

    /// Owned-tab cards land owned; wishlist cards land wanted; catalog cards
    /// land wanted unless the user already owns that printing.
    func defaultState(for card: CardRef, ownedIDs: Set<String>) -> SlotState {
        switch self {
        case .owned: .owned
        case .wishlist: .wanted
        case .search, .all: ownedIDs.contains(card.id) ? .owned : .wanted
        }
    }
}

/// An ordered, Instagram-style selection: tap to add, tap again to remove,
/// numbered in the order tapped. Survives switching picker tabs.
struct CardSelection: Equatable, Sendable {
    struct Pick: Equatable, Sendable {
        let card: CardRef
        let state: SlotState
    }

    private(set) var picks: [Pick] = []

    var count: Int { picks.count }
    var isEmpty: Bool { picks.isEmpty }

    func contains(_ card: CardRef) -> Bool { picks.contains { $0.card.id == card.id } }

    /// 1-based position for the badge, nil when not selected.
    func number(of card: CardRef) -> Int? {
        picks.firstIndex { $0.card.id == card.id }.map { $0 + 1 }
    }

    mutating func toggle(_ card: CardRef, state: SlotState) {
        if let index = picks.firstIndex(where: { $0.card.id == card.id }) {
            picks.remove(at: index)
        } else {
            picks.append(Pick(card: card, state: state))
        }
    }

    mutating func removeAll() { picks.removeAll() }

    /// "Add 5 cards"
    var addLabel: String {
        count == 1 ? "Add 1 card" : "Add \(count) cards"
    }

    /// Shown before adding when there are more cards than open pockets, so
    /// nothing is dropped silently. Nil when everything fits.
    static func overflowMessage(selected: Int, openPockets: Int) -> String? {
        guard selected > openPockets else { return nil }
        let pockets = openPockets == 1 ? "1 empty pocket" : "\(openPockets) empty pockets"
        let first = openPockets == 1 ? "the first card" : "the first \(openPockets)"
        return "\(selected) selected, \(pockets). Only \(first) will fit on this page."
    }
}

extension PageGrid {
    var openPocketCount: Int { slots.filter(\.isEmpty).count }

    /// Fills empty pockets with picks in selection order, starting at
    /// `start` (the pocket the user tapped) and wrapping to the top.
    /// Returns the picks that didn't fit.
    @discardableResult
    mutating func fill(with picks: [CardSelection.Pick], startingAt start: Int = 0) -> [CardSelection.Pick] {
        let begin = slots.indices.contains(start) ? start : 0
        let order = Array(slots.indices[begin...]) + Array(slots.indices[..<begin])
        var open = order.filter { slots[$0].isEmpty }[...]
        var leftover: [CardSelection.Pick] = []
        for pick in picks {
            if let index = open.popFirst() {
                setCard(pick.card, at: index, state: pick.state)
            } else {
                leftover.append(pick)
            }
        }
        return leftover
    }
}
