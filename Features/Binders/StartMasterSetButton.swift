import SwiftData
import SwiftUI

/// "Start master set binder" for one set, from Search's set filter or a
/// card's set line. Opens the master set sheet on that set (free limits and
/// the paywall apply), then opens the new binder.
struct StartMasterSetButton: View {
    /// The set, when known (Search's set filter).
    var cardSet: CardSetSummary?
    /// Otherwise the set is looked up from a card (card detail).
    var card: CardRef?
    /// Where it was started, for analytics: "search" or "card".
    let source: String

    @Environment(\.cardCatalog) private var catalog
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }) private var binders: [Binder]

    @State private var sheetSet: SheetSet?
    @State private var showPaywall = false
    @State private var created: Binder?
    @State private var isLooking = false

    /// The sheet's set: nil opens the set list when a card's set isn't found.
    private struct SheetSet: Identifiable {
        let cardSet: CardSetSummary?
        var id: String { cardSet?.id ?? "list" }
    }

    var body: some View {
        Button(action: start) {
            HStack(spacing: BindleSpacing.xs) {
                Image(systemName: "square.stack.3d.up").accessibilityHidden(true)
                Text("Start master set binder")
                Spacer(minLength: 0)
                if isLooking {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right").font(BindleIcon.chevron).accessibilityHidden(true)
                }
            }
            .font(BindleFont.body(.medium))
            .foregroundStyle(BindleColor.ink)
            .frame(minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLooking)
        .accessibilityHint(setName.map { "Makes a binder of every card in \($0), in set order" } ?? "")
        .accessibilityIdentifier("masterSet.start")
        .sheet(item: $sheetSet) { item in
            CompleteSetSheet(preselected: item.cardSet) { binder in
                analytics.track(.completeSetCreated, [
                    "cards": "\(binder.completeSetCardCount ?? 0)", "from": source,
                ])
                created = binder
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView(reason: .binders) }
        .navigationDestination(item: $created) { BinderDetailView(binder: $0) }
    }

    private var setName: String? { cardSet?.name ?? card?.setName }

    private func start() {
        guard BinderAccess(binders: binders, isPro: pro.isPro).canCreate else {
            showPaywall = true
            return
        }
        if let cardSet {
            sheetSet = SheetSet(cardSet: cardSet)
            return
        }
        guard let card else { return }
        isLooking = true
        Task {
            let sets = (try? await catalog.sets(language: card.language)) ?? []
            isLooking = false
            sheetSet = SheetSet(cardSet: sets.first { $0.name == card.setName && $0.language == card.language })
        }
    }
}
