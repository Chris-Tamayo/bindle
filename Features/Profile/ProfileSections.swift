import SwiftUI

/// Pro status with manage and restore (PRD: Monetization).
struct ProSection: View {
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @State private var showPaywall = false

    var body: some View {
        Section {
            if pro.isPro {
                LabeledContent(AppBrand.pro, value: pro.isSubscribed ? "Active" : "Granted")
                    .accessibilityIdentifier("profile.proStatus")
                if pro.isSubscribed, let manage = URL(string: "https://apps.apple.com/account/subscriptions") {
                    Link("Manage subscription", destination: manage)
                }
            } else {
                LabeledContent("Plan", value: "Free · \(BinderLimits.freePages) pages")
                    .accessibilityIdentifier("profile.proStatus")
                // On the button, not the section: a List gives a section's sheet to
                // every row, and the first tap then opened nothing.
                Button("Get \(AppBrand.pro)") { showPaywall = true }
                    .sheet(isPresented: $showPaywall) { PaywallView(reason: .upgrade) }
            }
            Button("Restore purchases") {
                Task {
                    await pro.restore()
                    if pro.isSubscribed { analytics.track(.subscriptionRestored) }
                }
            }
                .disabled(pro.isWorking)
            if let error = pro.errorText {
                Text(error).font(BindleFont.meta).foregroundStyle(BindleColor.error)
            }
        } header: {
            ListSectionLabel(AppBrand.pro)
        }
        .bindleRow()
    }
}

/// Community rules, terms, privacy and support (App Store 1.2, 5.1.1).
struct LegalSection: View {
    private let legal = LegalLinks.current

    var body: some View {
        Section {
            NavigationLink("Community rules") { CommunityRulesView() }
                .accessibilityIdentifier("profile.rules")
            if let terms = legal.terms { Link("Terms of Use", destination: terms) }
            if let privacy = legal.privacy { Link("Privacy Policy", destination: privacy) }
            if let support = legal.supportURL { Link("Contact support", destination: support) }
        } header: {
            ListSectionLabel("About")
        }
        .bindleRow()
    }
}

/// Opt out of first-party usage analytics and crash reports.
struct UsageDataSection: View {
    @Environment(\.analytics) private var analytics
    @State private var isOn: Bool?
    @State private var isAvailable = true

    var body: some View {
        if !isAvailable {
            EmptyView()
        } else if let isOn {
            Section {
                Toggle("Share usage data", isOn: Binding(get: { isOn }, set: { value in
                    self.isOn = value
                    Task { await analytics.setEnabled(value) }
                }))
                .accessibilityIdentifier("profile.usageData")
            } header: {
                ListSectionLabel("Privacy")
            } footer: {
                Text("Anonymous app events and crash reports help us fix bugs and decide what to build. "
                     + "Never sold, never used for ads.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .listRowInsets(EdgeInsets())
            }
            .bindleRow()
            .tint(BindleColor.switchOn)
        } else {
            Color.clear.frame(height: 0)
                .task {
                    isAvailable = await analytics.isAvailable
                    isOn = await analytics.isEnabled
                }
                .listRowBackground(Color.clear)
        }
    }
}
