import SwiftData
import SwiftUI

/// "Start master set binder" for one set, from Search's set filter or the
/// set's page. Opens the master set sheet on that set (free limits and the
/// paywall apply), then opens the new binder.
struct StartMasterSetButton: View {
    let cardSet: CardSetSummary
    /// Where it was started, for analytics: "search" or "set".
    let source: String

    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query private var pages: [Page]

    @State private var isChoosing = false
    @State private var showPaywall = false
    @State private var created: Binder?

    var body: some View {
        Button(action: start) {
            HStack(spacing: BindleSpacing.xs) {
                Image(systemName: "square.stack.3d.up").accessibilityHidden(true)
                Text("Start master set binder")
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(BindleIcon.chevron).accessibilityHidden(true)
            }
            .font(BindleFont.body(.medium))
            .foregroundStyle(BindleColor.ink)
            .frame(minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Makes a binder of every card in \(cardSet.name), in set order")
        .accessibilityIdentifier("masterSet.start")
        .sheet(isPresented: $isChoosing) {
            CompleteSetSheet(preselected: cardSet) { binder in
                analytics.track(.completeSetCreated, [
                    "cards": "\(binder.completeSetCardCount ?? 0)", "from": source,
                ])
                created = binder
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView(reason: .masterSets) }
        .navigationDestination(item: $created) { BinderDetailView(binder: $0) }
    }

    private func start() {
        if BinderAccess(pages: pages, isPro: pro.isPro).canStartMasterSet {
            isChoosing = true
        } else {
            showPaywall = true
        }
    }
}
