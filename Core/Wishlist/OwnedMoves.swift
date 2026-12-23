import Foundation
import SwiftData

/// When a card becomes owned it leaves the wishlist (owner, 2026-12-12): its
/// standalone wishlist items go, with an Undo. Only the exact printing moves
/// on its own; the same card in another printing is asked about.
enum OwnedMoveRules {
    /// Wishlist items (id, card) split by how they match the cards just owned:
    /// `exact` is the same printing, `loose` the same card in another printing.
    static func split(items: [(id: UUID, card: CardRef)], owned: [CardRef]) -> (exact: [UUID], loose: [UUID]) {
        let printings = Set(owned.map(\.printingKey))
        let cards = Set(owned.map(\.id))
        var exact: [UUID] = []
        var loose: [UUID] = []
        for item in items {
            if printings.contains(item.card.printingKey) {
                exact.append(item.id)
            } else if cards.contains(item.card.id) {
                loose.append(item.id)
            }
        }
        return (exact, loose)
    }

    /// Wanted pockets holding this card, exact printing first, then the same
    /// card in another printing; within each, most recently edited page first.
    static func wantedSlots(for card: CardRef, in pages: [WishlistPage]) -> [WantedSlot] {
        var slots: [WantedSlot] = []
        for page in pages.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            for (index, slot) in page.grid.slots.enumerated() where slot.state == .wanted {
                guard let held = slot.card, held.id == card.id else { continue }
                slots.append(WantedSlot(pageID: page.id, index: index, pageTitle: page.title,
                                        binderTitle: page.binderTitle, card: held,
                                        isExactPrinting: held.printingKey == card.printingKey))
            }
        }
        return slots.filter(\.isExactPrinting) + slots.filter { !$0.isExactPrinting }
    }
}

/// A wanted pocket a scanned or owned card could fill.
struct WantedSlot: Identifiable, Hashable, Sendable {
    let pageID: UUID
    let index: Int
    let pageTitle: String
    let binderTitle: String
    let card: CardRef
    let isExactPrinting: Bool

    var id: String { "\(pageID)-\(index)" }
}

/// What a move took off the wishlist, so Undo can put it back.
struct OwnedMove: Equatable {
    struct Removed: Equatable {
        let id: UUID
        let cardData: Data
        let targetPriceCents: Int?
        let createdAt: Date
    }

    var removed: [Removed] = []
    /// Same card, other printing: ask before removing these.
    var looseItemIDs: [UUID] = []
    /// The pocket the user marked owned (scan "Mark owned on <page>").
    var ownedSlots: [WantedSlot] = []
    /// Cards this move made owned, or wanted again, everywhere.
    var newlyOwned: [CardRef] = []
    var disowned: [CardRef] = []
    /// The conditions of the ones wanted again, by printing.
    var conditions: [String: CardCondition] = [:]
    /// How many pages that changed.
    var pages = 0

    var isEmpty: Bool { removed.isEmpty && ownedSlots.isEmpty && newlyOwned.isEmpty && disowned.isEmpty }
}

@MainActor
struct OwnedMoves {
    let context: ModelContext

    /// Call whenever cards become owned. Marks them owned on every page, removes
    /// their exact-printing wishlist items and reports same-card items in other
    /// printings.
    @discardableResult
    func cardsBecameOwned(_ cards: [CardRef]) -> OwnedMove {
        let change = OwnedLibrary(context: context).own(cards)
        let items = (try? context.fetch(FetchDescriptor<WishlistItem>())) ?? []
        let pairs = items.compactMap { item in item.card.map { (id: item.id, card: $0) } }
        let split = OwnedMoveRules.split(items: pairs, owned: cards)
        var move = OwnedMove(looseItemIDs: split.loose, newlyOwned: change.cards, pages: change.pages)
        for item in items where split.exact.contains(item.id) {
            move.removed.append(.init(id: item.id, cardData: item.cardData,
                                      targetPriceCents: item.targetPriceCents, createdAt: item.createdAt))
            context.delete(item)
        }
        BinderStore(context: context).persist()
        return move
    }

    /// Removes wishlist items the user agreed to remove (the loose matches).
    func removeItems(_ ids: [UUID]) -> [OwnedMove.Removed] {
        let items = (try? context.fetch(FetchDescriptor<WishlistItem>())) ?? []
        var removed: [OwnedMove.Removed] = []
        for item in items where ids.contains(item.id) {
            removed.append(.init(id: item.id, cardData: item.cardData,
                                 targetPriceCents: item.targetPriceCents, createdAt: item.createdAt))
            context.delete(item)
        }
        BinderStore(context: context).persist()
        return removed
    }

    /// Wanted pockets this card could fill, across every page.
    func wantedSlots(for card: CardRef) -> [WantedSlot] {
        OwnedMoveRules.wantedSlots(for: card, in: pages().compactMap(\.wishlistPage))
    }

    /// Marks a card wanted again, on every page.
    func disown(_ card: CardRef) -> OwnedMove {
        let change = OwnedLibrary(context: context).disown(card)
        BinderStore(context: context).persist()
        return OwnedMove(disowned: change.cards, conditions: change.conditions, pages: change.pages)
    }

    /// Marks a wanted pocket's card owned and takes it off the wishlist.
    func markOwned(_ slot: WantedSlot) -> OwnedMove {
        guard let page = pages().first(where: { $0.id == slot.pageID }) else { return OwnedMove() }
        let slots = page.grid.slots
        guard slots.indices.contains(slot.index), slots[slot.index].state == .wanted else { return OwnedMove() }
        var move = cardsBecameOwned([slot.card])
        move.ownedSlots = [slot]
        return move
    }

    /// Puts back what a move removed, and what was owned and wanted.
    func undo(_ move: OwnedMove) {
        for removed in move.removed {
            guard let card = try? JSONDecoder().decode(CardRef.self, from: removed.cardData) else { continue }
            let item = WishlistItem(card: card, now: removed.createdAt)
            item.id = removed.id
            item.cardData = removed.cardData
            item.targetPriceCents = removed.targetPriceCents
            context.insert(item)
        }
        let library = OwnedLibrary(context: context)
        library.disown(exactly: move.newlyOwned)
        library.own(move.disowned, conditions: move.conditions)
        BinderStore(context: context).persist()
    }

    private func pages() -> [Page] {
        (try? context.fetch(FetchDescriptor<Page>())) ?? []
    }
}
