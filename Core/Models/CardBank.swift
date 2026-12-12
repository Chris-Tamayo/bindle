import Foundation

/// A page's card bank: cards you're considering for the page but haven't put
/// in a pocket, so you can swap options in and out while deciding. Stored on
/// the page as a small list of card snapshots (no images), on this device only.
struct CardBank: Codable, Equatable, Sendable {
    /// Plenty for weighing options, and keeps the stored list small.
    static let limit = 60

    private(set) var cards: [CardRef] = []

    var isEmpty: Bool { cards.isEmpty }
    var isFull: Bool { cards.count >= Self.limit }

    func contains(_ id: String) -> Bool { cards.contains { $0.id == id } }

    /// Adds a card at the end, or at `index`. Ignores a card already here or a full bank.
    @discardableResult
    mutating func add(_ card: CardRef, at index: Int? = nil) -> Bool {
        guard !contains(card.id), !isFull else { return false }
        var card = card
        card.variants = nil
        cards.insert(card, at: min(max(index ?? cards.count, 0), cards.count))
        return true
    }

    mutating func remove(_ id: String) {
        cards.removeAll { $0.id == id }
    }

    /// The cards to show: all of them, or only ones you own.
    func shown(ownedOnly: Bool, ownedIDs: Set<String>) -> [CardRef] {
        ownedOnly ? cards.filter { ownedIDs.contains($0.id) } : cards
    }

    // MARK: Moving between the bank and the pockets

    /// Puts a bank card in a pocket. A card already in the pocket takes the
    /// bank card's place in the bank, so nothing is lost.
    static func place(_ id: String, into pocket: Int, state: SlotState,
                      grid: inout PageGrid, bank: inout CardBank) {
        guard grid.slots.indices.contains(pocket), let index = bank.cards.firstIndex(where: { $0.id == id }) else { return }
        let card = bank.cards[index]
        let displaced = grid.slots[pocket].card
        bank.cards.remove(at: index)
        grid.setCard(card, at: pocket, state: state)
        if let displaced { bank.add(displaced, at: index) }
    }

    /// Takes a card out of a pocket and keeps it in the bank.
    static func stash(_ pocket: Int, grid: inout PageGrid, bank: inout CardBank) {
        guard grid.slots.indices.contains(pocket), let card = grid.slots[pocket].card else { return }
        guard bank.contains(card.id) || bank.add(card) else { return }
        grid.clear(at: pocket)
    }
}
