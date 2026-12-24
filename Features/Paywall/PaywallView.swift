import SwiftUI

/// The paywall: shown when adding a 21st page or starting a second master set
/// on the free plan (PRD: Paywall rules), or from Profile. Plain sheet, price
/// and terms up front, visible close button, restore,
/// no trial, no gold styling, no dark patterns.
struct PaywallView: View {
    enum Reason: Identifiable {
        case pages, masterSets, upgrade, customMasterSet

        var id: Self { self }
    }

    var reason: Reason = .pages
    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    @Environment(\.analytics) private var analytics
    @State private var plan = ProPlan.monthly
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

                    if pro.products.count > 1 {
                        OptionBoxes(options: pro.products.map(\.plan), selection: $plan, title: \.title, identifier: "paywall.plan")
                    }

                    VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                        if let product {
                            Text(product.priceLabel)
                                .font(BindleFont.title.monospacedDigit())
                                .foregroundStyle(BindleColor.ink)
                                .accessibilityIdentifier("paywall.price")
                            if let perMonth = product.perMonth {
                                Text("About \(perMonth) a month.")
                            }
                            Text(Self.renewalTerms(product.plan))
                        } else {
                            Text(pro.isLoadingProducts ? "Loading the price…" : "Couldn't load the price from the App Store.")
                        }
                        Text(Self.cancelTerms)
                        Text("Discover, search, likes and saves stay free either way.")
                    }
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)

                    if let product {
                        Button(pro.isWorking ? "Working…" : "Subscribe for \(product.priceLabel)") {
                            Task {
                                if await pro.purchase(product.plan) {
                                    analytics.track(.subscriptionStarted)
                                    dismiss()
                                }
                            }
                        }
                        .buttonStyle(PillButtonStyle())
                        .disabled(pro.isWorking)
                        .accessibilityIdentifier("paywall.subscribe")
                    } else {
                        Button("Try again") {
                            Task { await pro.loadProducts() }
                        }
                        .buttonStyle(PillButtonStyle())
                        .disabled(pro.isLoadingProducts)
                    }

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

    /// The chosen plan, or the only one on sale. Nil until the App Store answers.
    private var product: ProProduct? {
        pro.products.first { $0.plan == plan } ?? pro.products.first
    }

    static func headline(_ reason: Reason) -> String {
        switch reason {
        case .pages: "You've used your \(BinderLimits.freePages) free pages"
        case .masterSets: "You've used your free master set"
        case .upgrade: "Unlimited pages and master sets"
        case .customMasterSet: "Custom master sets are \(AppBrand.pro)"
        }
    }

    /// What the reason adds above the plan's pitch.
    static func lead(_ reason: Reason) -> String? {
        switch reason {
        case .customMasterSet:
            "Collect every card of one Pokémon or its family, across sets, in a binder of its own."
        case .masterSets:
            "To start a different set for free, delete your master set binder first."
        case .pages, .upgrade:
            nil
        }
    }

    static let pitch = "The free plan has \(BinderLimits.freePages) pages, in as many binders as you like, "
        + "plus one master set of any size. \(AppBrand.pro) gives you unlimited pages and master sets."

    static func renewalTerms(_ plan: ProPlan) -> String {
        "Billed \(plan.title.lowercased()) to your Apple ID. Renews automatically each \(plan.unit) until you cancel. "
            + "Cancel anytime in Settings › Apple ID › Subscriptions, at least 24 hours before renewal."
    }

    static let cancelTerms = "If you cancel, you keep every binder and page and can still edit them. "
        + "You just can't add pages past \(BinderLimits.freePages) or start another master set."
}

/// Free pages used, always visible on the Collection tab (PRD: Free tier).
struct PageUsageView: View {
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            Text(BinderLimits.usageLabel(count))
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityIdentifier("pages.usage")
            ProgressView(value: Double(min(count, BinderLimits.freePages)), total: Double(BinderLimits.freePages))
                .tint(BindleColor.accent)
                .accessibilityHidden(true)
        }
    }
}
