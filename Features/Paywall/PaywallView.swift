import SwiftUI

/// The paywall: shown when creating a 4th binder or adding a 41st page to a
/// free binder (PRD: Paywall rules), or from Profile. Plain sheet, price and terms up front, visible close button, restore,
/// no trial, no gold styling, no dark patterns.
struct PaywallView: View {
    enum Reason: Identifiable {
        case binders, pages, upgrade, customMasterSet

        var id: Self { self }
    }

    var reason: Reason = .binders
    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    @Environment(\.analytics) private var analytics
    private let legal = LegalLinks.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    Text(Self.headline(reason))
                        .font(BindleFont.largeTitle)
                        .tracking(BindleTracking.largeTitle)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityIdentifier("paywall.headline")
                    if let lead = Self.lead(reason) {
                        Text(lead)
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.ink)
                    }
                    Text(Self.pitch)
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.ink)

                    VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                        Text("\(price)/month")
                            .font(BindleFont.title.monospacedDigit())
                            .foregroundStyle(BindleColor.ink)
                            .accessibilityIdentifier("paywall.price")
                        Text("Billed monthly to your Apple ID. Renews automatically each month until you cancel. "
                             + "Cancel anytime in Settings › Apple ID › Subscriptions, at least 24 hours before renewal.")
                        Text(Self.cancelTerms)
                        Text("Discover, search, likes and saves stay free either way.")
                    }
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)

                    Button(pro.isWorking ? "Working…" : "Subscribe for \(price)/month") {
                        Task {
                            if await pro.purchase() {
                                analytics.track(.subscriptionStarted)
                                dismiss()
                            }
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(pro.isWorking)
                    .accessibilityIdentifier("paywall.subscribe")

                    Button("Restore purchases") {
                        Task {
                            await pro.restore()
                            if pro.isPro {
                                analytics.track(.subscriptionRestored)
                                dismiss()
                            }
                        }
                    }
                    .buttonStyle(PlainTextButtonStyle(weight: .semibold))
                    .disabled(pro.isWorking)

                    if let error = pro.errorText {
                        Text(error).font(BindleFont.meta).foregroundStyle(BindleColor.error)
                    }

                    HStack(spacing: BindleSpacing.md) {
                        if let terms = legal.terms { Link("Terms of Use", destination: terms) }
                        if let privacy = legal.privacy { Link("Privacy Policy", destination: privacy) }
                    }
                    .font(BindleFont.meta)
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle(AppBrand.pro)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Close") { dismiss() }.accessibilityIdentifier("paywall.close")
                }
                .plainToolbarItem()
            }
            .task {
                analytics.track(.paywallViewed)
                await pro.start()
            }
        }
    }

    private var price: String { pro.product?.displayPrice ?? "$4.99" }

    static func headline(_ reason: Reason) -> String {
        switch reason {
        case .binders: "You've used your \(BinderLimits.freeBinders) free binders"
        case .pages: "This binder is full"
        case .upgrade: "Unlimited binders and pages"
        case .customMasterSet: "Custom master sets are \(AppBrand.pro)"
        }
    }

    /// What the reason adds above the plan's pitch.
    static func lead(_ reason: Reason) -> String? {
        reason == .customMasterSet
            ? "Collect every card of one Pokémon or its family, across sets, in a binder of its own."
            : nil
    }

    static let pitch = "Free binders hold \(BinderLimits.freePagesPerBinder) pages each, and you get "
        + "\(BinderLimits.freeBinders). \(AppBrand.pro) gives you unlimited binders and pages."

    static let cancelTerms = "If you cancel, you keep every binder and page. "
        + "The first \(BinderLimits.freeBinders) binders stay editable and the rest become read-only "
        + "until you resubscribe. A binder over \(BinderLimits.freePagesPerBinder) pages keeps them all "
        + "but can't take new ones."
}

/// Free-tier capacity, always visible on the Binders tab (PRD: Free tier).
struct BinderUsageView: View {
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            Text(BinderLimits.usageLabel(count))
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityIdentifier("binders.usage")
            ProgressView(value: Double(min(count, BinderLimits.freeBinders)), total: Double(BinderLimits.freeBinders))
                .tint(BindleColor.accent)
                .accessibilityHidden(true)
        }
    }
}

/// Shown on binders that are over the free limit after Pro lapses.
struct ReadOnlyBanner: View {
    var body: some View {
        Text("Read-only. Resubscribe to Pro, or delete a binder to get back to 3, to edit this one.")
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.ink)
            .padding(BindleSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Rectangle().fill(BindleColor.surface))
            .overlay(Rectangle().strokeBorder(BindleColor.hairline))
            .accessibilityIdentifier("binder.readOnly")
    }
}
