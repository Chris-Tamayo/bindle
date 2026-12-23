import Foundation

/// Which pages "Add to page" offers (Chris, 2026-12-23). A master set's pages
/// are left out: each pocket there belongs to one card of the set.
enum AddToPageRules {
    /// A binder's own pages, without the ones a master set made.
    static func pages(in binder: Binder) -> [Page] {
        binder.orderedPages.filter { !$0.isSetPage }
    }

    /// Binders worth listing: all but those holding nothing but a master set.
    static func binders(_ binders: [Binder]) -> [Binder] {
        binders.filter { binder in
            binder.pages.isEmpty || binder.pages.contains { !$0.isSetPage }
        }
    }

    /// Master set pockets still waiting for this card, one per printing the set collects.
    static func masterSetSlots(for card: CardRef, in pages: [Page]) -> [WantedSlot] {
        let setPages = pages.filter { $0.isSetPage && $0.binder != nil && $0.binder?.archivedAt == nil }
        return OwnedMoveRules.wantedSlots(for: card, in: setPages.compactMap(\.wishlistPage))
    }
}
