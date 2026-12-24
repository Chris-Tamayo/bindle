import SwiftData
import SwiftUI

/// Settings › Sync. On as soon as someone signs in, with a switch to turn it
/// off. It asks only when the binders here sync with a different account.
struct SyncSection: View {
    let user: UUID

    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.appConfiguration) private var configuration
    @Environment(\.modelContext) private var context
    @Query private var binders: [Binder]
    @Query private var pages: [Page]
    @Query private var wishlistItems: [WishlistItem]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    var body: some View {
        Section {
            if sync.isOn(for: user), asksFirst {
                otherAccount
            } else {
                Toggle("Sync", isOn: Binding(get: { sync.isOn(for: user) }, set: { isOn in
                    sync.setOn(isOn, for: user)
                    if isOn { syncNow() }
                }))
                .tint(BindleColor.switchOn)
                .accessibilityIdentifier("profile.sync")
                if sync.isOn(for: user) {
                    LabeledContent("Status", value: statusText)
                    Button("Sync now") { syncNow() }
                } else {
                    note("Changes stay on this iPhone. What's already in your account stays there.")
                }
            }
        } header: {
            ListSectionLabel("Sync")
        }
        .bindleRow()
    }

    private var asksFirst: Bool {
        sync.belongsToAnotherAccount(than: user) && !(binders.isEmpty && pages.isEmpty && ownedCards.isEmpty && wishlistItems.isEmpty)
    }

    @ViewBuilder
    private var otherAccount: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text(whatIsHere)
                .font(BindleFont.body)
            note("You can add private copies to this account. The other account keeps its own. Nothing syncs until you choose.")
        }
        Button("Add to this account") {
            try? sync.addDeviceBinders(to: user, context: context)
            syncNow()
        }
        .accessibilityIdentifier("profile.addBinders")
        Button("Keep sync off") { sync.setOn(false, for: user) }
            .accessibilityIdentifier("profile.keepSyncOff")
    }

    private var whatIsHere: String {
        let (count, thing) = !binders.isEmpty ? (binders.count, "binder")
            : !pages.isEmpty ? (pages.count, "page") 
            : !ownedCards.isEmpty ? (ownedCards.count, "owned card") : (wishlistItems.count, "wishlist card")
        return count == 1
            ? "The \(thing) on this iPhone syncs with a different account."
            : "The \(count) \(thing)s on this iPhone sync with a different account."
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
    }

    private var statusText: String {
        switch sync.status {
        case .idle: "On"
        case .syncing: "Syncing…"
        case .synced(let date): "Synced \(date.formatted(.relative(presentation: .named)))"
        case .failed(let message): message
        }
    }

    private func syncNow() {
        guard let http = configuration.supabaseHTTP else { return }
        let remote = SupabaseSyncRemote(http: http, auth: auth, user: user)
        Task { await sync.sync(user: user, remote: remote, context: context) }
    }
}
