import SwiftData
import SwiftUI

/// Watches every page and binder and shows the 100% celebration when one
/// just completes, wherever the last card was marked owned: the builder,
/// scan, the wishlist or the picker. What's already complete when the app
/// opens never celebrates.
struct CompletionWatcher: ViewModifier {
    @Query private var pages: [Page]
    @Query private var binders: [Binder]
    @State private var last: CompletionCelebration.Snapshot?
    @State private var milestone: CompletionCelebration.Milestone?

    func body(content: Content) -> some View {
        let snapshot = Self.snapshot(pages: pages, binders: binders)
        content
            .overlay(alignment: .bottom) {
                if let milestone {
                    CelebrationCard(milestone: milestone) { self.milestone = nil }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onAppear { if last == nil { last = snapshot } }
            .onChange(of: snapshot) { _, now in
                defer { last = now }
                guard let before = last else { return }
                let memory = CelebrationMemory()
                let found = CompletionCelebration.justCompleted(before: before, after: now, shown: memory.shown)
                memory.remember(found.record)
                if let next = found.milestone { milestone = next }
            }
    }

    static func snapshot(pages: [Page], binders: [Binder]) -> CompletionCelebration.Snapshot {
        CompletionCelebration.Snapshot(
            pages: pages.map { .init(id: $0.id, title: $0.title, isComplete: CompletionCelebration.isFull($0.grid.progress)) },
            binders: binders.map { binder in
                let used = binder.pages.map(\.grid.progress).filter { $0.filled > 0 }
                let isMasterSet = binder.completeSetID != nil
                // A master set is done when every card in it is owned. Any other
                // binder, when each page with cards is full and owned; a
                // one-page binder's moment is its page's.
                let isComplete = isMasterSet
                    ? binder.progress.isComplete
                    : used.count > 1 && used.allSatisfy(CompletionCelebration.isFull)
                return .init(
                    item: .init(id: binder.id, title: binder.title, isComplete: isComplete),
                    isMasterSet: isMasterSet,
                    pageIDs: binder.orderedPages.map(\.id)
                )
            }
        )
    }
}

extension View {
    func celebratesCompletions() -> some View { modifier(CompletionWatcher()) }
}
