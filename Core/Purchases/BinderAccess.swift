import Foundation

/// Applies the free-tier rules to the user's live (non-archived) binders.
struct BinderAccess {
    let readOnlyIDs: Set<UUID>
    let liveCount: Int
    let isPro: Bool

    init(binders: [Binder], isPro: Bool) {
        let live = binders.filter { $0.archivedAt == nil }
        self.isPro = isPro
        liveCount = live.count
        readOnlyIDs = BinderLimits.readOnlyBinderIDs(live.map { (id: $0.id, createdAt: $0.createdAt) }, isPro: isPro)
    }

    var canCreate: Bool { BinderLimits.canCreateBinder(existing: liveCount, isPro: isPro) }

    func isReadOnly(_ binder: Binder) -> Bool { readOnlyIDs.contains(binder.id) }

    /// Free binders hold 40 pages. Pro is unlimited.
    func canAddPages(_ count: Int = 1, to binder: Binder) -> Bool {
        BinderLimits.canAddPages(count, existing: binder.pages.count, isPro: isPro)
    }
}
