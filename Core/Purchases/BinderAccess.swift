import Foundation

/// Applies the free-tier rules to everything the user has. Pass every page,
/// drafts included: a page outside a binder counts like any other.
struct BinderAccess {
    /// Pages the user made: every live page that isn't part of a master set.
    let ownPageCount: Int
    /// Binders holding a master set.
    let masterSetCount: Int
    let isPro: Bool

    init(pages: [Page], isPro: Bool) {
        let live = pages.filter { $0.binder?.archivedAt == nil }
        self.isPro = isPro
        ownPageCount = live.filter { !$0.isSetPage }.count
        masterSetCount = Set(live.filter(\.isSetPage).compactMap { $0.binder?.id }).count
    }

    /// Whether `count` new pages fit. A new binder needs room for its first page.
    func canAddPages(_ count: Int = 1) -> Bool {
        BinderLimits.canAddPages(count, existing: ownPageCount, isPro: isPro)
    }

    /// Moving a page adds none, unless it leaves a master set and becomes the user's own.
    func canMove(_ page: Page) -> Bool { !page.isSetPage || canAddPages() }

    var canStartMasterSet: Bool { BinderLimits.canStartMasterSet(existing: masterSetCount, isPro: isPro) }
}
