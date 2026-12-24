import Foundation

/// Which binders and pages are offered for adding a card or a page. Master sets
/// are left out (Chris, 2026-12-24): their pages are already laid out, and each
/// pocket belongs to one card of the set.
enum AddToPageRules {
    /// A binder's own pages, without the ones a master set made.
    static func pages(in binder: Binder) -> [Page] {
        binder.orderedPages.filter { !$0.isSetPage }
    }

    /// Every binder but the ones under "Master sets" in the Collection tab, also
    /// when they hold a page of your own: that page is added to from its binder.
    static func binders(_ binders: [Binder]) -> [Binder] {
        binders.filter { !$0.isMasterSetBinder }
    }

    /// Master set pockets still waiting for this card, one per printing the set collects.
    static func masterSetSlots(for card: CardRef, in pages: [Page]) -> [WantedSlot] {
        let setPages = pages.filter { $0.isSetPage && $0.binder != nil && $0.binder?.archivedAt == nil }
        return OwnedMoveRules.wantedSlots(for: card, in: setPages.compactMap(\.wishlistPage))
    }

    /// Master set pages waiting for any of these scanned cards, and how many.
    static func setPages(wanting cards: [CardRef], in binders: [Binder]) -> [(page: Page, count: Int)] {
        let ids = Set(cards.map(\.id))
        return binders.flatMap(\.orderedPages).filter(\.isSetPage).compactMap { page in
            let found = Set(page.grid.slots.filter { $0.state == .wanted }.compactMap(\.card?.id)).intersection(ids)
            return found.isEmpty ? nil : (page, found.count)
        }
    }
}
