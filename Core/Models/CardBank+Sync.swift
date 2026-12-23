import Foundation

/// Backing a bank up to the account (Chris, 2026-12-23), card by card, so two
/// devices can change the same bank. The later change to a card wins, except
/// that an owned card is never dropped by a device that didn't know it was
/// owned. The server decides that (`sync_card_bank`).
extension CardBank {
    struct Change: Codable, Equatable, Sendable {
        var date: Date
        /// Owned here before or after the change, so taking it out was on purpose.
        var knewOwned: Bool
    }

    /// How long another device's copy of a page can bring a card back to the bank.
    static let placedMemory: TimeInterval = 30 * 24 * 60 * 60

    /// Notes a change for the next upload. Call it before a card stops being
    /// owned here, and after it becomes owned.
    mutating func noteChange(_ key: String, now: Date = .now) {
        guard let pending else { return }
        let knewOwned = ownedKeys?.contains(key) == true || pending[key]?.knewOwned == true
        self.pending?[key] = Change(date: now, knewOwned: knewOwned)
    }

    mutating func notePlaced(_ key: String, now: Date = .now) {
        placed = (placed ?? [:]).filter { now.timeIntervalSince($0.value) < Self.placedMemory }
        placed?[key] = now
    }

    func wasPlaced(_ key: String, now: Date = .now) -> Bool {
        placed?[key].map { now.timeIntervalSince($0) < Self.placedMemory } ?? false
    }

    /// True when it holds an owned card the account hasn't got.
    var hasUnsavedOwnedCards: Bool {
        ownedCards.contains { pending?[$0.printingKey] != nil || pending == nil }
    }

    // MARK: Uploading

    /// Before the first upload, everything here is new to the account.
    mutating func beginSync(now: Date = .now) {
        guard pending == nil else { return }
        pending = [:]
        for card in cards { noteChange(card.printingKey, now: now) }
    }

    /// Everything here belongs to a new bank the account hasn't seen.
    mutating func markUnsynced() {
        pending = nil
        placed = nil
    }

    /// The changes to upload, or nil when there are none.
    func upload(for bankID: UUID) -> BankUpload? {
        guard let pending, !pending.isEmpty else { return nil }
        let places = Dictionary(cards.enumerated().map { ($1.printingKey, $0) }, uniquingKeysWith: { first, _ in first })
        return BankUpload(bankId: bankID, cards: pending.keys.sorted().compactMap { key in
            guard let change = pending[key] else { return nil }
            let place = places[key]
            return BankUpload.Item(
                key: key, card: place.map { cards[$0] }, position: place ?? 0,
                owned: place != nil && ownedKeys?.contains(key) == true,
                knewOwned: change.knewOwned, editedAt: change.date, removed: place == nil
            )
        })
    }

    /// The account has these changes. One made again since still has to go up.
    mutating func confirm(_ sent: CardBank) {
        pending = pending?.filter { key, change in sent.pending?[key] != change }
    }

    // MARK: Downloading

    /// Takes the account's cards, except where a change here still has to go
    /// up: the answer to that one comes with the next sync.
    mutating func apply(_ remote: [BankCard]) {
        beginSync()
        for item in remote.sorted(by: { $0.position < $1.position }) where pending?[item.key] == nil {
            if let card = item.card, !item.removed {
                if !contains(item.key) { cards.append(Self.stored(card)) }
                setOwned(item.key, item.owned)
            } else {
                setOwned(item.key, false)
                cards.removeAll { $0.printingKey == item.key }
            }
        }
    }
}

/// Wire format for `sync_card_bank`: one bank's changes.
struct BankUpload: Encodable, Equatable, Sendable {
    struct Item: Encodable, Equatable, Sendable {
        let key: String
        let card: CardRef?
        let position: Int
        let owned: Bool
        let knewOwned: Bool
        let editedAt: Date
        let removed: Bool
    }

    /// The binder's id, or the page's for one outside a binder.
    let bankId: UUID
    let cards: [Item]
}

/// Wire format for `my_card_banks`: one card in one bank.
struct BankCard: Decodable, Equatable, Sendable {
    let bankId: UUID
    let key: String
    /// Nil once removed.
    let card: CardRef?
    let position: Int
    let owned: Bool
    let removed: Bool
}

struct BankChanges: Decodable, Equatable, Sendable {
    var cards: [BankCard]
    var serverTime: Date
}

enum BankWriteResult: String, Sendable {
    case saved
    /// Its binder or page was deleted on another device.
    case gone
    /// Past the server's limit, far above the app's. It stays on this device.
    case full
}
