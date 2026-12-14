import Foundation

/// The 100% moment (PRD v1.4 K5): when a page, a binder or a master set
/// reaches 100% owned, one small celebration and an offer to share. One
/// moment, not a gamification layer, and never twice for the same thing.
enum CompletionCelebration {
    /// What a page or binder looks like for completion: its id, its title and
    /// whether every card on it is owned (with at least one card).
    /// 100% owned: every pocket on the page holds an owned card ("9 of 9 owned").
    static func isFull(_ progress: PageProgress) -> Bool {
        progress.capacity > 0 && progress.owned == progress.capacity
    }

    struct Item: Hashable, Sendable {
        let id: UUID
        let title: String
        let isComplete: Bool
    }

    struct BinderItem: Hashable, Sendable {
        let item: Item
        let isMasterSet: Bool
        /// The binder's pages, to name the one that finished it.
        let pageIDs: [UUID]
    }

    /// Everything the watcher compares from one change to the next.
    struct Snapshot: Hashable, Sendable {
        var pages: [Item] = []
        var binders: [BinderItem] = []

        var completeKeys: Set<String> {
            Set(pages.filter(\.isComplete).map { Milestone.key(.page, $0.id) }
                + binders.filter(\.item.isComplete).map { Milestone.key($0.isMasterSet ? .masterSet : .binder, $0.item.id) })
        }
    }

    struct Milestone: Identifiable, Equatable, Sendable {
        let id: String
        let kind: CelebrationKind
        let title: String
        /// The page to share as a picture: the page itself, or the page that
        /// finished the binder.
        let pageID: UUID?

        static func key(_ kind: CelebrationKind, _ id: UUID) -> String { "\(kind.rawValue)-\(id.uuidString)" }
    }

    /// What just reached 100% between two snapshots, most significant first:
    /// a master set, then a binder, then a page. Things already celebrated,
    /// and anything complete in the first snapshot, never count. `record` is
    /// every key that just completed, so a page that finishes its binder isn't
    /// celebrated again on its own later.
    static func justCompleted(
        before: Snapshot, after: Snapshot, shown: Set<String>
    ) -> (milestone: Milestone?, record: Set<String>) {
        let new = after.completeKeys.subtracting(before.completeKeys).subtracting(shown)
        guard !new.isEmpty else { return (nil, []) }
        let newPages = after.pages.filter { new.contains(Milestone.key(.page, $0.id)) }
        for kind in [CelebrationKind.masterSet, .binder] {
            if let binder = after.binders.first(where: { new.contains(Milestone.key(kind, $0.item.id)) }) {
                let finisher = newPages.first { binder.pageIDs.contains($0.id) }?.id ?? binder.pageIDs.first
                return (Milestone(id: Milestone.key(kind, binder.item.id), kind: kind, title: binder.item.title, pageID: finisher), new)
            }
        }
        guard let page = newPages.first else { return (nil, new) }
        return (Milestone(id: Milestone.key(.page, page.id), kind: .page, title: page.title, pageID: page.id), new)
    }
}

/// What reached 100%.
enum CelebrationKind: String, Sendable {
    case page, binder, masterSet

    var headline: String {
        switch self {
        case .page: "Page complete"
        case .binder: "Binder complete"
        case .masterSet: "Master set complete"
        }
    }
}

/// Remembers what was celebrated, so it shows once.
struct CelebrationMemory {
    static let key = "celebratedCompletions"
    var defaults: UserDefaults = .standard

    var shown: Set<String> { Set(defaults.stringArray(forKey: Self.key) ?? []) }

    func remember(_ keys: Set<String>) {
        guard !keys.isEmpty else { return }
        defaults.set(Array(shown.union(keys)).sorted(), forKey: Self.key)
    }
}
