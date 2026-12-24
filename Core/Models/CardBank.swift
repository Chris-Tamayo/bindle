import Foundation

/// A binder's card bank (owner, 2026-12-15): cards you're considering but
/// haven't put in a pocket, ready for any page in the binder, so you can swap
/// options in and out while deciding. A standalone page has its own. Stored
/// as a small list of card snapshots (no images), and backed up to the account
/// (`CardBank+Sync`); never published.
struct CardBank: Codable, Equatable, Sendable {
    /// Plenty for weighing options across a binder, and keeps the stored list small.
    static let limit = 500

    var cards: [CardRef] = []
    /// Printings here that you own, so a card set aside stays in your
    /// collection. Optional: banks stored before this have none.
    var ownedKeys: Set<String>?
    /// Changes the account doesn't have yet, by printing. Nil until the bank
    /// first syncs, when everything in it is new.
    var pending: [String: Change]?
    /// Owned cards that went from here to a pocket, and when, in case another
    /// device's copy of that page replaces this one (`SyncEngine`).
    var placed: [String: Date]?

    init() {}

    /// A stored bank; empty when there's none or it can't be read.
    init(data: Data?) {
        self = data.flatMap { try? JSONDecoder().decode(CardBank.self, from: $0) } ?? CardBank()
    }

    /// What to store: nil for an empty bank with nothing left to tell the account.
    var data: Data? {
        let isDone = isEmpty && pending?.isEmpty != false && placed == nil
        return isDone ? nil : try? JSONEncoder().encode(self)
    }

    var isEmpty: Bool { cards.isEmpty }
    var isFull: Bool { cards.count >= Self.limit }

    var ownedCards: [CardRef] { cards.filter(isOwned) }

    func isOwned(_ card: CardRef) -> Bool { ownedKeys?.contains(card.printingKey) == true }

    /// Marks a card here owned or not, without noting it for the account.
    mutating func setOwned(_ key: String, _ isOwned: Bool) {
        if isOwned { ownedKeys = (ownedKeys ?? []).union([key]) } else { ownedKeys?.remove(key) }
        if ownedKeys?.isEmpty == true { ownedKeys = nil }
    }

    /// Keeps an owned card here, past the limit rather than lose it.
    mutating func keepOwned(_ card: CardRef) {
        guard !contains(card.printingKey) || !isOwned(card) else { return }
        if !contains(card.printingKey) { cards.append(Self.stored(card)) }
        setOwned(card.printingKey, true)
        noteChange(card.printingKey)
    }

    /// Keeps the card but no longer as owned.
    mutating func unmarkOwned(_ key: String) {
        guard ownedKeys?.contains(key) == true else { return }
        noteChange(key)
        setOwned(key, false)
    }

    static func stored(_ card: CardRef) -> CardRef {
        var card = card
        card.variants = nil
        card.nameJa = nil
        return card
    }

    /// Cards are told apart by printing, so two printings of a card can both be here.
    func contains(_ key: String) -> Bool { cards.contains { $0.printingKey == key } }

    /// Adds a card at the end, or at `index`. Ignores a card already here or a full bank.
    @discardableResult
    mutating func add(_ card: CardRef, at index: Int? = nil) -> Bool {
        guard !contains(card.printingKey), !isFull else { return false }
        cards.insert(Self.stored(card), at: min(max(index ?? cards.count, 0), cards.count))
        noteChange(card.printingKey)
        return true
    }

    /// Adds another bank's cards after these, skipping ones already here.
    /// Goes past the limit rather than lose a card, as when page banks join
    /// their binder's.
    mutating func absorb(_ other: CardBank) {
        for card in other.cards {
            if other.isOwned(card) {
                keepOwned(card)
            } else if !contains(card.printingKey) {
                cards.append(card)
                noteChange(card.printingKey)
            }
        }
        if let theirs = other.placed { placed = (placed ?? [:]).merging(theirs) { max($0, $1) } }
    }

    /// Undoes taking a card out. Goes past the limit rather than lose it.
    mutating func putBack(_ card: CardRef, at index: Int, owned: Bool) {
        if !contains(card.printingKey) {
            cards.insert(card, at: min(index, cards.count))
            noteChange(card.printingKey)
        }
        if owned { keepOwned(card) }
    }

    mutating func remove(_ key: String) {
        guard contains(key) else { return }
        noteChange(key)
        setOwned(key, false)
        cards.removeAll { $0.printingKey == key }
    }

    /// Empties the bank, as when its cards join another one.
    mutating func removeAll() {
        for card in cards { remove(card.printingKey) }
        placed = nil
    }

    /// The cards to show: all of them, or only ones you own.
    func shown(ownedOnly: Bool, owned: OwnedSet) -> [CardRef] {
        ownedOnly ? cards.filter(owned.covers) : cards
    }

    // MARK: Moving between the bank and the pockets

    /// Puts a bank card in a pocket. A card already in the pocket takes the
    /// bank card's place in the bank, so nothing is lost.
    static func place(_ key: String, into pocket: Int, state: SlotState,
                      grid: inout PageGrid, bank: inout CardBank) {
        guard grid.slots.indices.contains(pocket), let index = bank.cards.firstIndex(where: { $0.printingKey == key }) else { return }
        let card = bank.cards[index]
        let displaced = grid.slots[pocket]
        if bank.isOwned(card), state == .owned { bank.notePlaced(key) }
        bank.remove(key)
        grid.setCard(card, at: pocket, state: state)
        guard let old = displaced.card else { return }
        // A straight swap, so it goes in even when the bank is over its limit.
        if !bank.contains(old.printingKey) {
            bank.cards.insert(stored(old), at: min(index, bank.cards.count))
            bank.noteChange(old.printingKey)
        }
        if displaced.state == .owned { bank.keepOwned(old) }
    }

    /// Takes a card out of a pocket and keeps it in the bank. False when the
    /// bank is full, so it stays in its pocket.
    @discardableResult
    static func stash(_ pocket: Int, grid: inout PageGrid, bank: inout CardBank) -> Bool {
        guard grid.slots.indices.contains(pocket), let card = grid.slots[pocket].card else { return true }
        guard bank.contains(card.printingKey) || bank.add(card) else { return false }
        if grid.slots[pocket].state == .owned { bank.keepOwned(card) }
        grid.clear(at: pocket)
        return true
    }

    /// Adds cards in order and returns how many a full bank left out.
    mutating func addAll(_ cards: [CardRef]) -> Int {
        var leftOut = 0
        for card in cards where !contains(card.printingKey) {
            if !add(card) { leftOut += 1 }
        }
        return leftOut
    }
}
