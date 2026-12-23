import Foundation
import SwiftData

/// Own a card once and it's owned on every page and binder (Chris,
/// 2026-12-23). Changes the list of `OwnedCard`s and rewrites the owned marks
/// on pages to match. Callers save.
@MainActor
struct OwnedLibrary {
    let context: ModelContext

    /// What a change did: the cards whose ownership changed, and how many
    /// pages look different.
    struct Change: Equatable {
        var cards: [CardRef] = []
        var pages = 0
        /// Conditions that left with cards no longer owned, by printing, for Undo.
        var conditions: [String: CardCondition] = [:]
    }

    var owned: OwnedSet { OwnedSet(ownedCards()) }

    func ownedCards() -> [OwnedCard] {
        (try? context.fetch(FetchDescriptor<OwnedCard>(predicate: #Predicate { $0.isOwned == true }))) ?? []
    }

    // MARK: Owning and not owning

    @discardableResult
    func own(_ cards: [CardRef], conditions: [String: CardCondition] = [:], now: Date = .now) -> Change {
        var records = self.records(), owned = self.owned
        var change = Change()
        for card in cards where !owned.covers(card) {
            record(card, in: &records, now: now)
            records[card.printingKey]?.condition = conditions[card.printingKey]
            owned.insert(card.printingKey)
            change.cards.append(card)
        }
        if !change.cards.isEmpty { change.pages = mark(pages(), as: owned) }
        return change
    }

    /// The card is wanted again, on every page. A card with no printing named
    /// means every printing of it, since any of them marks it owned.
    @discardableResult
    func disown(_ card: CardRef, now: Date = .now) -> Change {
        let held = ownedCards().compactMap(\.card)
        return disown(exactly: held.filter { owned in
            card.variant == nil ? owned.id == card.id : owned.printingKey == card.printingKey
        }, now: now)
    }

    /// Takes these printings off the list, as Undo does after `own`.
    @discardableResult
    func disown(exactly cards: [CardRef], now: Date = .now) -> Change {
        var records = self.records()
        var change = Change(cards: cards)
        for card in cards {
            guard let record = records[card.printingKey], record.isOwned else { continue }
            change.conditions[card.printingKey] = record.condition
            record.isOwned = false
            record.conditionRaw = nil
            record.touch(now)
        }
        let owned = OwnedSet(records.values)
        // Pockets with no printing named were owned through these. Noted as
        // not owned too, or their marks would look like cards nobody listed.
        for card in cards where !owned.ids.contains(card.id) && records[card.id] == nil {
            var plain = card
            plain.variant = nil
            let record = OwnedCard(card: plain, isOwned: false, now: now)
            context.insert(record)
            records[card.id] = record
        }
        if !cards.isEmpty { change.pages = mark(pages(), as: owned) }
        return change
    }

    // MARK: Condition

    /// The list's entry for a card on a page: its own printing, or for a card
    /// with no printing named, one you have.
    func entry(for card: CardRef) -> OwnedCard? {
        Self.entry(for: card, in: ownedCards())
    }

    static func entry(for card: CardRef, in owned: [OwnedCard]) -> OwnedCard? {
        // The same choice as the Owned tab, which shows a named printing over
        // one with none.
        let prefix = "\(card.id)#"
        let named = card.variant == nil
            ? owned.filter { $0.isOwned && $0.printingKey.hasPrefix(prefix) }.min { $0.printingKey < $1.printingKey } : nil
        return named ?? owned.first { $0.isOwned && $0.printingKey == card.printingKey }
    }

    func setCondition(_ condition: CardCondition?, for card: CardRef) {
        guard let entry = entry(for: card), entry.condition != condition else { return }
        entry.condition = condition
        entry.touch()
    }

    // MARK: Keeping pages in step

    /// Which owned marks on pages count as cards you own but haven't listed.
    enum Learning {
        /// An edit just made here: every one.
        case edits
        /// A page from before the list, or from another device: ones the list
        /// has never heard of. The list wins over the rest.
        case found
    }

    /// Lists newly owned cards on `pages`, then makes the marks match the
    /// list. Returns how many pages changed.
    @discardableResult
    func reconcile(_ pages: [Page], learning: Learning, now: Date = .now) -> Int {
        guard !pages.isEmpty else { return 0 }
        let marked = pages.flatMap { $0.grid.slots.compactMap { $0.state == .owned ? $0.card : nil } }
        return reconcile(marked, on: pages, learning: learning, now: now)
    }

    /// Everything marked owned before this list existed (pages and card banks)
    /// joins it. Owned on one page and wanted on another becomes owned on both.
    /// Safe to run again: cards marked wanted since stay wanted.
    func adoptMarks() {
        let pages = self.pages()
        reconcile(pages.ownedCards, on: pages, learning: .found, now: .now)
        for old in (try? context.fetch(FetchDescriptor<OwnedCopies>(predicate: #Predicate { $0.conditionRaw != nil }))) ?? [] {
            let key = old.printingKey, unknown = OwnedCard.unknownDate
            let entry = try? context.fetch(FetchDescriptor<OwnedCard>(
                predicate: #Predicate { $0.printingKey == key && $0.editedAt == unknown && $0.conditionRaw == nil }
            )).first
            entry?.conditionRaw = old.conditionRaw
        }
    }

    /// Pages edited since the last save (`BinderStore.persist`).
    func settleEdits() {
        let edited = (context.insertedModelsArray + context.changedModelsArray).compactMap { $0 as? Page }
        reconcile(edited.filter { !$0.isDeleted }, learning: .edits)
    }

    @discardableResult
    private func reconcile(_ marked: [CardRef], on pages: [Page], learning: Learning, now: Date) -> Int {
        var records = self.records()
        var owned = OwnedSet(records.values)
        var grew = false
        for card in marked where !owned.covers(card) {
            if learning == .found, records[card.printingKey] != nil { continue }
            record(card, in: &records, now: learning == .edits ? now : OwnedCard.unknownDate)
            owned.insert(card.printingKey)
            grew = true
        }
        return mark(grew ? self.pages() : pages, as: owned)
    }

    /// Rewrites every page, after the list changed somewhere else.
    @discardableResult
    func markAllPages() -> Int { mark(pages(), as: owned) }

    private func mark(_ pages: [Page], as owned: OwnedSet) -> Int {
        pages.filter { $0.setMarks(owned) }.count
    }

    private func record(_ card: CardRef, in records: inout [String: OwnedCard], now: Date) {
        if let record = records[card.printingKey] {
            record.isOwned = true
            record.card = card
            record.touch(now)
        } else {
            let record = OwnedCard(card: card, now: now)
            context.insert(record)
            records[card.printingKey] = record
        }
    }

    private func records() -> [String: OwnedCard] {
        let all = (try? context.fetch(FetchDescriptor<OwnedCard>())) ?? []
        return Dictionary(all.map { ($0.printingKey, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func pages() -> [Page] { (try? context.fetch(FetchDescriptor<Page>())) ?? [] }
}

extension PageGrid {
    /// The same cards, marked owned or wanted by what you own.
    func marked(_ owned: OwnedSet) -> PageGrid {
        var grid = self
        for (index, slot) in slots.enumerated() {
            guard let card = slot.card else { continue }
            if owned.covers(card) { grid.markOwned(at: index) } else { grid.markWanted(at: index) }
        }
        return grid
    }
}
