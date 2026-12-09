import SwiftUI

/// Pro status with manage and restore (PRD: Monetization).
struct ProSection: View {
    @Environment(ProStore.self) private var pro
    @State private var showPaywall = false

    var body: some View {
        Section {
            if pro.isPro {
                LabeledContent("Bindle Pro", value: pro.isSubscribed ? "Active" : "Granted")
                    .accessibilityIdentifier("profile.proStatus")
                if pro.isSubscribed, let manage = URL(string: "https://apps.apple.com/account/subscriptions") {
                    Link("Manage subscription", destination: manage)
                }
            } else {
                LabeledContent("Plan", value: "Free · 3 binders")
                    .accessibilityIdentifier("profile.proStatus")
                Button("Get Bindle Pro") { showPaywall = true }
            }
            Button("Restore purchases") { Task { await pro.restore() } }
                .disabled(pro.isWorking)
            if let error = pro.errorText {
                Text(error).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
            }
        } header: {
            Text("Bindle Pro")
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

/// Community rules, terms, privacy and support (App Store 1.2, 5.1.1).
struct LegalSection: View {
    private let legal = LegalLinks.current

    var body: some View {
        Section("About") {
            NavigationLink("Community rules") { CommunityRulesView() }
                .accessibilityIdentifier("profile.rules")
            if let terms = legal.terms { Link("Terms of Use", destination: terms) }
            if let privacy = legal.privacy { Link("Privacy Policy", destination: privacy) }
            if let support = legal.supportURL { Link("Contact support", destination: support) }
        }
    }
}
