import Foundation

/// Page size is a binder setting (owner, 2026-12-15): chosen when the binder
/// is made, changeable later, and every page in the binder follows it.
/// Standalone pages (not in a binder) keep their own size. The per-page
/// layout stays in the data and on the server; this keeps them in step.
extension Binder {
    /// The binder's page size: its first page's (binders made before this
    /// rule may have mixed sizes), or the default when it has no pages.
    var pageLayout: PageLayout {
        orderedPages.first?.grid.layout ?? defaultLayout
    }
}

extension Page {
    /// Cards that wouldn't fit at `layout` and would go to the card bank.
    func cardsToBank(resizingTo layout: PageLayout) -> [CardRef] {
        grid.cardsRemoved(changingTo: layout)
    }

    /// Changes the page size. Cards that no longer fit go to the card bank
    /// (the binder's, or a standalone page's own), never dropped. Changes nothing and returns false when the bank
    /// hasn't room for them.
    @discardableResult
    func resize(to layout: PageLayout) -> Bool {
        var grid = self.grid
        guard grid.layout != layout else { return true }
        let moving = grid.cardsRemoved(changingTo: layout)
        var bank = self.bank
        let newIDs = Set(moving.map(\.printingKey)).subtracting(bank.cards.map(\.printingKey))
        guard bank.cards.count + newIDs.count <= CardBank.limit else { return false }
        let owned = AlreadyOwned.printings(in: [grid])
        for card in moving {
            if owned.contains(card.printingKey) {
                bank.keepOwned(card)
            } else {
                bank.add(card)
            }
        }
        grid.changeLayout(to: layout)
        self.bank = bank
        self.grid = grid
        return true
    }
}

extension BinderStore {
    /// How many cards a binder-wide size change would move to its card bank.
    func cardsToBank(_ binder: Binder, resizingTo layout: PageLayout) -> Int {
        binder.pages.reduce(0) { $0 + $1.cardsToBank(resizingTo: layout).count }
    }

    /// Sets a binder's page size and applies it to all its pages. Returns the
    /// pages left at their old size because the card bank was full.
    @discardableResult
    func setPageLayout(_ layout: PageLayout, for binder: Binder) -> [Page] {
        binder.defaultLayout = layout
        binder.touch()
        let stuck = binder.orderedPages.filter { !$0.resize(to: layout) }
        persist()
        return stuck
    }

    func setPageBackground(_ background: PageBackground, for binder: Binder) {
        binder.pageBackground = background
        binder.touch()
        persist()
    }

    /// A standalone page's size, from its own menu.
    @discardableResult
    func setPageLayout(_ layout: PageLayout, for page: Page) -> Bool {
        let changed = page.resize(to: layout)
        persist()
        return changed
    }
}
