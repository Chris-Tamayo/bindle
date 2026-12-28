import SwiftUI

/// Pro status with manage and restore (PRD: Monetization).
struct ProSection: View {
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @State private var showPaywall = false

    var body: some View {
        Section {
            if pro.isPro {
                LabeledContent(AppBrand.pro, value: pro.isSubscribed ? "Active" : pro.grant?.label ?? "Free")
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
            // CardCorpus's data is CC BY 4.0, which asks for this credit.
            if let cardCorpus = URL(string: "https://www.cardcorpus.com") {
                Link("Card data from CardCorpus (CC BY 4.0)", destination: cardCorpus)
                    .accessibilityIdentifier("profile.cardCorpus")
            }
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
                Text("What you do in the app, such as your card searches and the cards and pages you open, plus crash reports. "
                     + "It helps us fix bugs and decide what to build. It's linked to your account when you're "
                     + "signed in, or to a random ID when you aren't. Never sold, never used for ads.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.bottom, BindleSpacing.xs) // the divider clipped the last line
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

/// Clears the cards this device remembers opening, which "For you" uses.
/// Separate from usage data: nothing already sent to the server changes.
struct ViewingHistorySection: View {
    var log = InterestLog.standard
    @State private var isEmpty = true
    @State private var confirmClear = false

    var body: some View {
        Section {
            // The sheet sits on the button: on a section, a List gives it to every row.
            Button(isEmpty ? "No viewing history" : "Clear viewing history") { confirmClear = true }
                .disabled(isEmpty)
                .accessibilityIdentifier("profile.clearViewingHistory")
                .confirmSheet(isPresented: $confirmClear) {
                    ConfirmPrompt(
                        title: "Clear viewing history?",
                        message: "This iPhone forgets which cards you opened. Usage data already sent stays on our servers.",
                        actions: [ConfirmAction("Clear history") {
                            log.clearViewed()
                            isEmpty = true
                        }]
                    )
                }
        } header: {
            ListSectionLabel("Viewing history")
        } footer: {
            Text("The last \(InterestLog.cap) cards you opened, kept on this iPhone and used for the \"For you\" label "
                 + "on Discover. Your binders, wishlist, likes and saves still count toward it.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.bottom, BindleSpacing.xs) // the divider clipped the last line
                .listRowInsets(EdgeInsets())
        }
        .bindleRow()
        .onAppear { isEmpty = log.viewed.isEmpty }
    }
}
