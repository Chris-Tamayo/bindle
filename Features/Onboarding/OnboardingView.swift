import SwiftUI

/// The welcome tour's screens, in order.
enum WelcomeStep: Int, CaseIterable {
    /// Set once the tour is over. The key predates the tour, so people who
    /// finished the old onboarding don't see it.
    static let doneKey = "onboarding.done"

    case design, masterSets, discover, signIn

    /// The screen after this one, or nil when the tour is over. Someone
    /// already signed in (the account outlives a reinstall) isn't asked again.
    func next(isSignedIn: Bool) -> WelcomeStep? {
        let next = WelcomeStep(rawValue: rawValue + 1)
        return next == .signIn && isSignedIn ? nil : next
    }

    /// Where Skip goes: to sign-in, or into the app when signed in.
    static func afterSkip(isSignedIn: Bool) -> WelcomeStep? { isSignedIn ? nil : .signIn }

    var previous: WelcomeStep? { WelcomeStep(rawValue: rawValue - 1) }

    /// The screens this person sees, for the dots.
    static func shown(isSignedIn: Bool) -> [WelcomeStep] {
        isSignedIn ? allCases.filter { $0 != .signIn } : allCases
    }
}

/// First launch (Chris, 2026-12-23): what the app does in three screens, then
/// sign in or continue as a guest. Moved by its buttons, like the Highlights
/// welcome pages. Skip goes to the sign-in screen.
struct OnboardingView: View {
    /// Called with the tab to open; onboarding is done either way.
    let finish: (AppTab) -> Void

    @State private var step: WelcomeStep = .design
    /// Skip jumps ahead, so Back returns to the screen it was tapped on.
    @State private var skippedFrom: WelcomeStep?
    @Environment(AuthService.self) private var auth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSignedIn: Bool { !auth.isSigningIn }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { space in
                ScrollView {
                    content(in: space.size)
                        .padding(.horizontal, BindleSpacing.pageMargin)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: contentAlignment)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
            .id(step)
            .transition(.opacity)
            if !auth.isChoosingUsername { footer }
        }
        .background(BindleColor.background.ignoresSafeArea())
        .task { await ImagePrefetcher.prefetch(WelcomeTourSample.imageURLs) }
        .onChange(of: auth.isSigningIn) { _, isSigningIn in
            if !isSigningIn, step == .signIn { finish(.discover) }
        }
    }

    // MARK: Header and footer

    private var header: some View {
        HStack {
            if step.previous != nil, !auth.isChoosingUsername {
                HeaderIconButton("Back", systemImage: "chevron.left", action: back)
                    .padding(.leading, -BindleSpacing.row) // optical: the chevron sits on the page margin
                    .accessibilityIdentifier("onboarding.back")
            }
            Spacer()
            if step != .signIn {
                HeaderTextButton(title: "Skip") {
                    skippedFrom = step
                    go(to: WelcomeStep.afterSkip(isSignedIn: isSignedIn))
                }
                .accessibilityIdentifier("onboarding.skip")
            }
        }
        .frame(minHeight: BindleMetrics.minTapTarget)
        .padding(.horizontal, BindleSpacing.pageMargin)
    }

    private var footer: some View {
        VStack(spacing: BindleSpacing.sm) {
            dots
            if step == .signIn {
                VStack(spacing: 0) {
                    Button("Continue as guest") { finish(.discover) }
                        .buttonStyle(PlainTextButtonStyle())
                        .accessibilityIdentifier("onboarding.guest")
                    Text("Your binders stay on this iPhone. You can sign in later.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Button(action: next) {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("onboarding.next")
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.sm)
    }

    private var dots: some View {
        let steps = WelcomeStep.shown(isSignedIn: isSignedIn)
        return HStack(spacing: BindleSpacing.xs) {
            ForEach(steps, id: \.self) { item in
                Circle()
                    .fill(item == step ? BindleColor.ink : BindleColor.fieldBorder)
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Screen \(step.rawValue + 1) of \(steps.count)")
    }

    // MARK: Moving

    private func next() { go(to: step.next(isSignedIn: isSignedIn)) }

    private func back() {
        let target = step == .signIn ? skippedFrom ?? step.previous : step.previous
        skippedFrom = nil
        if let target { go(to: target) }
    }

    /// Nil ends the tour.
    private func go(to target: WelcomeStep?) {
        guard let target else { return finish(.discover) }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { step = target }
    }

    // MARK: Screens

    /// The tour's words sit just above the button, so they don't move
    /// between screens; the sign-in screen starts at the top.
    private var contentAlignment: Alignment { step == .signIn ? .top : .bottom }

    @ViewBuilder
    private func content(in size: CGSize) -> some View {
        switch step {
        case .design:
            feature("Design your pages", "Search for any card or scan the ones you have, then place them pocket by pocket.",
                    in: size) { DesignPageArt() }
        case .masterSets:
            feature("Track master sets", "See the cards you own, the ones you're missing and what it costs to complete.",
                    in: size) { MasterSetArt() }
        case .discover:
            feature("Copy pages you love", "Browse pages other collectors made and add any of them to your own binder.",
                    in: size) { DiscoverPagesArt() }
        case .signIn: signIn
        }
    }

    private func feature(
        _ title: String, _ line: String, in size: CGSize, @ViewBuilder art: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.md) {
            art()
                // Its words are part of the picture, so they don't grow.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(height: size.height * (typeSize.isAccessibilitySize ? 0.4 : 0.7))
            heading(title, line)
        }
    }

    private func heading(_ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            screenTitle(title)
            Text(line)
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func screenTitle(_ title: String) -> some View {
        Text(title)
            .font(BindleFont.screenTitle)
            .tracking(BindleFont.screenTitleTracking)
            .foregroundStyle(BindleColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("onboarding.title")
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            if !auth.isChoosingUsername { screenTitle("Back up your binders") }
            SignInOptionsView(
                subtitle: "With an account your binders are backed up, and you can like, save and publish pages."
            )
        }
        .padding(.vertical, BindleSpacing.sm)
    }
}
