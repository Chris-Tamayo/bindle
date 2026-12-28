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
/// sign in or continue as a guest. Swipe either way or tap Continue; the dots
/// show the place. Skip goes to the sign-in screen.
struct OnboardingView: View {
    /// Called with the tab to open; onboarding is done either way.
    let finish: (AppTab) -> Void

    /// The screen in view, moved by swiping or by the buttons.
    @State private var position: WelcomeStep? = .design
    @State private var isKeyboardUp = false
    @Environment(AuthService.self) private var auth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var step: WelcomeStep { position ?? .design }
    private var isSignedIn: Bool { !auth.isSigningIn }
    /// Keeps the sign-in screen in place while the tour fades out after signing in.
    private var steps: [WelcomeStep] { WelcomeStep.shown(isSignedIn: isSignedIn && step != .signIn) }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { space in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(steps, id: \.self) { item in
                            screen(item, in: space.size)
                                .frame(width: space.size.width, height: space.size.height)
                                // Only the screen in view is read out.
                                .accessibilityHidden(item != step)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $position)
                .scrollIndicators(.hidden)
            }
            // While typing an email or its code, the room above the keyboard goes
            // to the field and its button.
            if !isKeyboardUp { footer }
        }
        .background(BindleColor.background.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardUp = false
        }
        .accessibilityAction(.escape, back)
        .task { await ImagePrefetcher.prefetch(WelcomeTourSample.imageURLs) }
        .onChange(of: auth.isSigningIn) { _, isSigningIn in
            if !isSigningIn, step == .signIn { finish(.discover) }
        }
    }

    // MARK: Header and footer

    private var header: some View {
        HStack {
            Spacer()
            if step != .signIn {
                HeaderTextButton(title: "Skip") { go(to: WelcomeStep.afterSkip(isSignedIn: isSignedIn)) }
                    .accessibilityIdentifier("onboarding.skip")
            }
        }
        .frame(minHeight: BindleMetrics.minTapTarget)
        .padding(.horizontal, BindleSpacing.pageMargin)
    }

    private var footer: some View {
        VStack(spacing: BindleSpacing.sm) {
            dots
            ZStack(alignment: .top) {
                // The taller of the two sets the height, so nothing jumps
                // between screens. Large text needs the room instead.
                if step == .signIn || !typeSize.isAccessibilitySize {
                    guestButton.shown(step == .signIn)
                }
                if step != .signIn { continueButton }
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.sm)
    }

    private var continueButton: some View {
        Button(action: next) {
            Text("Continue").frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle())
        .accessibilityIdentifier("onboarding.next")
    }

    private var guestButton: some View {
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
    }

    /// Progress, and VoiceOver's way back and forth: swipe up or down on it.
    private var dots: some View {
        HStack(spacing: BindleSpacing.xs) {
            ForEach(steps, id: \.self) { item in
                Circle()
                    .fill(item == step ? BindleColor.ink : BindleColor.fieldBorder)
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tour screen")
        .accessibilityValue("\(step.rawValue + 1) of \(steps.count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if step != steps.last { next() }
            case .decrement: back()
            @unknown default: break
            }
        }
        .accessibilityIdentifier("onboarding.dots")
    }

    // MARK: Moving

    private func next() { go(to: step.next(isSignedIn: isSignedIn)) }

    private func back() {
        if let previous = step.previous { go(to: previous) }
    }

    /// Nil ends the tour.
    private func go(to target: WelcomeStep?) {
        guard let target else { return finish(.discover) }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { position = target }
    }

    // MARK: Screens

    @ViewBuilder
    private func screen(_ item: WelcomeStep, in size: CGSize) -> some View {
        switch item {
        case .design:
            feature("Design your pages", "Search for any card or scan the ones you have, then place them pocket by pocket.",
                    in: size) { DesignPageArt() }
        case .masterSets:
            feature("Track master sets", "See the cards you own, the ones you're missing and what it costs to complete.",
                    in: size) { MasterSetArt() }
        case .discover:
            feature("Copy pages you love", "Browse pages other collectors made and add any of them to your own binder.",
                    in: size) { DiscoverPagesArt() }
        case .signIn:
            ScrollViewReader { scroll in
                ScrollView { signIn.modifier(TourColumn()) }
                    // It has to move for a drag to close the keyboard, even when it all fits.
                    .scrollBounceBehavior(isKeyboardUp ? .always : .basedOnSize)
                    .scrollDismissesKeyboard(.interactively)
                    // On a small phone the button under the field still starts below the keyboard.
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            // Not quite the bottom, so the button doesn't touch the keyboard.
                            scroll.scrollTo(SignInOptionsView.emailID, anchor: UnitPoint(x: 0.5, y: 0.96))
                        }
                    }
            }
        }
    }

    /// The art fills all the room above the words, starting under Skip, and
    /// the words sit just above the dots so they don't move between screens.
    @ViewBuilder
    private func feature(
        _ title: String, _ line: String, in size: CGSize, @ViewBuilder art: () -> some View
    ) -> some View {
        // Its words are part of the picture, so they don't grow.
        let picture = art().dynamicTypeSize(...DynamicTypeSize.large)
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    picture.frame(height: size.height * 0.4)
                    heading(title, line)
                }
                .modifier(TourColumn())
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                picture.frame(maxHeight: .infinity)
                heading(title, line)
            }
            .modifier(TourColumn())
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
            screenTitle("Back up your binders")
            SignInOptionsView(
                subtitle: "With an account your binders are backed up, and you can like, save and publish pages."
            )
        }
        .padding(.vertical, BindleSpacing.sm)
    }
}

/// The tour's page margins and widest column.
private struct TourColumn: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, BindleSpacing.pageMargin)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
    }
}

private extension View {
    /// Keeps its room while hidden, out of reach of taps and VoiceOver.
    func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0).disabled(!isShown).accessibilityHidden(!isShown)
    }
}
