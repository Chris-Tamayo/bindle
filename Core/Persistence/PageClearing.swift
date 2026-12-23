import Foundation
import SwiftData

/// "Clear page" (Chris, 2026-12-23): empties every pocket so the page can start
/// over. Owned cards go to the card bank, still owned, so nothing leaves the
/// collection unnoticed; wanted cards are removed.
struct ClearedPage {
    fileprivate let gridData: Data
    /// Printings clearing put in the bank, and ones there it marked owned.
    fileprivate let banked: Set<String>
    fileprivate let marked: Set<String>
    fileprivate let sourcePageID: UUID?
    fileprivate let sourceCreatorUsername: String?
}

extension Page {
    /// Says what clearing does, before it happens.
    var clearMessage: String {
        let owned = grid.progress.owned, wanted = grid.progress.wanted
        var parts: [String] = []
        if owned > 0 {
            parts.append(owned == 1
                ? "Your owned card goes to the card bank and still counts as owned."
                : "Your \(owned) owned cards go to the card bank and still count as owned.")
        }
        if wanted > 0 {
            parts.append(wanted == 1 ? "The wanted card is removed." : "The \(wanted) wanted cards are removed.")
        }
        if isPublic { parts.append("The page leaves Discover until every pocket is filled again.") }
        return parts.joined(separator: " ")
    }
}

extension BinderStore {
    @discardableResult
    func clear(_ page: Page) -> ClearedPage {
        let before = page.bank
        var bank = before
        for slot in page.grid.slots where slot.state == .owned {
            if let card = slot.card { bank.keepOwned(card) }
        }
        let cleared = ClearedPage(
            gridData: page.gridData,
            banked: Set(bank.cards.map(\.printingKey)).subtracting(before.cards.map(\.printingKey)),
            marked: Set(bank.ownedCards.map(\.printingKey)).subtracting(before.ownedCards.map(\.printingKey)),
            sourcePageID: page.sourcePageID,
            sourceCreatorUsername: page.sourceCreatorUsername
        )
        page.bank = bank
        // Nothing of the copied design is left to credit.
        page.sourcePageID = nil
        page.sourceCreatorUsername = nil
        page.grid = PageGrid(layout: page.grid.layout)
        persist()
        return cleared
    }

    func undo(_ cleared: ClearedPage, on page: Page) {
        page.gridData = cleared.gridData
        var bank = page.bank
        for key in cleared.banked { bank.remove(key) }
        for key in cleared.marked { bank.unmarkOwned(key) }
        page.bank = bank
        page.sourcePageID = cleared.sourcePageID
        page.sourceCreatorUsername = cleared.sourceCreatorUsername
        page.touch()
        persist()
    }
}

extension Collection where Element == Page {
    /// Every card marked owned, in pockets and in card banks. What you own is
    /// `OwnedLibrary`'s to say; these are the marks it keeps in step.
    var ownedCards: [CardRef] {
        flatMap { $0.grid.slots.compactMap { $0.state == .owned ? $0.card : nil } } + banks.flatMap(\.bank.ownedCards)
    }

    /// Pages, plus each card bank as a place of its own ("Pulls · Card bank") for the cards there you own.
    func ownedInputs(_ owned: OwnedSet) -> [OwnedCollection.PageInput] {
        map(\.ownedInput) + banks.map { page in
            OwnedCollection.PageInput(id: page.binder?.id ?? page.id, title: "Card bank", binderTitle: page.binder?.title,
                                      grid: PageGrid(), updatedAt: page.updatedAt, bankCards: page.bank.cards.filter(owned.covers))
        }
    }

    /// One page for each card bank in use.
    private var banks: [Page] {
        var seen = Set<UUID>()
        return filter { page in
            (page.binder?.bankData != nil || page.bankData != nil) && seen.insert(page.binder?.id ?? page.id).inserted
        }
    }
}
