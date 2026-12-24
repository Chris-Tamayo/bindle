import Foundation
import Observation

/// Undo for a page while its screen is open (Chris, 2026-12-24). Changes save
/// by themselves, so Undo takes back the last one and "Undo all changes" puts
/// the page back to how it was when it was opened.
///
/// It covers the pockets, the name, a standalone page's size, and what the
/// changes did to the card bank. Owning a card is about the collection, not
/// this page, so an undone page shows what's owned now.
@MainActor
@Observable
final class PageHistory {
    private struct Step {
        /// The page before the change.
        let before: Content
        let bank: BankChange
        var isUndoAll = false
    }

    private var steps: [Step] = []
    /// Offers Undo for a change that needs pointing out. Any later change ends it.
    var toast: UndoToastContent?

    @ObservationIgnored private var last: Content
    @ObservationIgnored private var bank: CardBank
    @ObservationIgnored private var binderID: UUID?

    init(_ page: Page) {
        last = Content(page)
        bank = page.bank
        binderID = page.binder?.id
    }

    var canUndo: Bool { !steps.isEmpty }
    /// False right after "Undo all changes", when there's nothing left to put back.
    var canUndoAll: Bool { steps.last.map { !$0.isUndoAll } ?? false }

    /// The page is on screen again. Other pages may have used the bank since.
    func resume(_ page: Page) {
        bank = page.bank
        record(page)
    }

    /// Notes what changed since the last call, as one step. Call after every edit.
    func record(_ page: Page) {
        let now = Content(page), nowBank = page.bank
        let before = last, bankBefore = bank
        let sameBinder = binderID == page.binder?.id
        (last, bank, binderID) = (now, nowBank, page.binder?.id)

        let moved = !now.matches(before)
        // A binder's pages share one size, so one page can't go back to another.
        let resizedByBinder = page.binder != nil && now.grid.layout != before.grid.layout
        // Nothing to upload: the change came from another device.
        let fromElsewhere = moved && !page.needsSync
        guard sameBinder, !resizedByBinder, !fromElsewhere else {
            steps = []
            toast = nil
            return
        }
        let change = BankChange(from: bankBefore, to: nowBank)
        guard moved || !change.isEmpty else { return }
        steps.append(Step(before: before, bank: change))
        toast = nil
    }

    /// Shows Undo for the change just recorded.
    func offerUndo(_ message: String) {
        toast = UndoToastContent(message: message)
    }

    func undo(on page: Page, store: BinderStore) {
        guard let step = steps.popLast() else { return }
        toast = nil
        restore([step], on: page, store: store)
    }

    /// Itself a step, so Undo brings the changes back.
    func undoAll(on page: Page, store: BinderStore) {
        guard canUndoAll else { return }
        let before = Content(page), bankBefore = page.bank
        restore(steps.reversed(), on: page, store: store)
        steps.append(Step(before: before, bank: BankChange(from: bankBefore, to: page.bank), isUndoAll: true))
        offerUndo("All changes undone")
    }

    /// Takes back `steps`, newest first.
    private func restore(_ steps: [Step], on page: Page, store: BinderStore) {
        guard let target = steps.last?.before else { return }
        let owned = OwnedLibrary(context: store.context).owned
        var bank = page.bank
        for step in steps { step.bank.revert(in: &bank, owned: owned) }
        page.bank = bank
        if !target.matches(Content(page)) { target.apply(to: page, owned: owned) }
        store.persist()
        last = Content(page)
        self.bank = page.bank
    }
}

extension PageHistory {
    /// What Undo puts back on the page.
    private struct Content {
        let grid: PageGrid
        let title: String
        let tags: [String]
        let sourcePageID: UUID?
        let sourceCreatorUsername: String?

        @MainActor
        init(_ page: Page) {
            grid = page.grid
            title = page.title
            tags = page.tags
            sourcePageID = page.sourcePageID
            sourceCreatorUsername = page.sourceCreatorUsername
        }

        /// The same cards in the same pockets, whether or not they're owned.
        func matches(_ other: Content) -> Bool {
            title == other.title && grid.layout == other.grid.layout
                && grid.slots.map(\.card?.printingKey) == other.grid.slots.map(\.card?.printingKey)
        }

        @MainActor
        func apply(to page: Page, owned: OwnedSet) {
            page.title = title
            page.tags = tags
            page.sourcePageID = sourcePageID
            page.sourceCreatorUsername = sourceCreatorUsername
            page.grid = grid.marked(owned)
        }
    }

    /// A card a change took out of the bank, and where it was.
    private struct TakenCard {
        let card: CardRef
        let index: Int
        let wasOwned: Bool
    }

    /// What one change did to the card bank, card by card, so undoing it keeps
    /// whatever else is in there.
    private struct BankChange {
        private let added: [String]
        private let taken: [TakenCard]
        private let marked: [String]

        var isEmpty: Bool { added.isEmpty && taken.isEmpty && marked.isEmpty }

        init(from old: CardBank, to new: CardBank) {
            let oldKeys = Set(old.cards.map(\.printingKey)), newKeys = Set(new.cards.map(\.printingKey))
            // Once a bank syncs, a change made here is waiting to upload; one
            // from another device isn't, and isn't this page's to undo.
            func isLocal(_ key: String) -> Bool { new.pending.map { $0[key] != nil } ?? true }
            added = new.cards.map(\.printingKey).filter { !oldKeys.contains($0) && isLocal($0) }
            taken = old.cards.enumerated().compactMap { index, card in
                guard !newKeys.contains(card.printingKey), isLocal(card.printingKey) else { return nil }
                return TakenCard(card: card, index: index, wasOwned: old.isOwned(card))
            }
            marked = new.ownedCards.map(\.printingKey).filter { key in
                oldKeys.contains(key) && old.ownedKeys?.contains(key) != true && isLocal(key)
            }
        }

        func revert(in bank: inout CardBank, owned: OwnedSet) {
            for key in added { bank.remove(key) }
            for key in marked { bank.unmarkOwned(key) }
            for item in taken { bank.putBack(item.card, at: item.index, owned: item.wasOwned && owned.covers(item.card)) }
        }
    }
}

/// The histories of the pages seen in one visit, so swiping to the next page
/// and back keeps Undo.
@MainActor
final class PageHistories {
    /// Holds on to the page too, so its identity isn't reused.
    private var byPage: [ObjectIdentifier: (page: Page, history: PageHistory)] = [:]

    /// Starts one the first time a page is shown. By object, not `page.id`,
    /// which changes when the page takes a copy from Discover.
    func history(for page: Page) -> PageHistory {
        if let known = byPage[ObjectIdentifier(page)] { return known.history }
        let history = PageHistory(page)
        byPage[ObjectIdentifier(page)] = (page, history)
        return history
    }
}
