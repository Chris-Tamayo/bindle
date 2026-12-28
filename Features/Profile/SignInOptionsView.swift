import SwiftUI

/// The sign-in block: an optional title, a line on why, full-width buttons with
/// the icon on the left (Google, Apple, Email), then the terms line. An account
/// without a username then gets the full-screen username step over it.
/// Left-aligned like every other block in the app (owner, 2026-12-11: centered
/// text next to left-aligned screens "looks like two different apps").
struct SignInOptionsView: View {
    /// The email fields and their button, for `keepsEmailSignInVisible`.
    fileprivate static let emailID = "signIn.emailFields"

    var title: String?
    var subtitle: String?
    @Environment(AuthService.self) private var auth
    @State private var isOnScreen = false
    @State private var showsUsernameStep = false
    @State private var typedUsername = ""

    var body: some View {
        options
            .frame(maxWidth: 480, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            // In a List row the stack otherwise gets a row height that clips its text (audit).
            .fixedSize(horizontal: false, vertical: true)
            .onAppear {
                isOnScreen = true
                if auth.isChoosingUsername { showsUsernameStep = true }
            }
            .onDisappear { isOnScreen = false }
            // Another tab can hold a second sign-in block. Only the one in use shows the step.
            .onChange(of: auth.isChoosingUsername) { _, isChoosing in
                if isChoosing { typedUsername = "" }
                showsUsernameStep = isChoosing && isOnScreen
            }
            .fullScreenCover(isPresented: $showsUsernameStep) { UsernameStepView(username: $typedUsername) }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.md) {
            if title != nil || subtitle != nil {
                VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                    if let title {
                        Text(title)
                            .font(BindleFont.title)
                            .tracking(BindleTracking.title)
                            .foregroundStyle(BindleColor.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let subtitle {
                        Text(subtitle)
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: BindleSpacing.sm) {
                SignInWithGoogleButtonView()
                SignInWithAppleButtonView()
                EmailSignInView().id(Self.emailID)
            }
            // Under the buttons (owner, 2026-12-12).
            TermsLine()
            if !auth.isAvailable {
                Text("Sign-in isn't set up in this build yet.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension View {
    /// On a scroll view holding `SignInOptionsView`: keeps the email or code
    /// field and its button above the keyboard.
    func keepsEmailSignInVisible() -> some View { modifier(EmailSignInScroll()) }
}

private struct EmailSignInScroll: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        ScrollViewReader { scroll in
            content.onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    // Not quite the bottom, so the button doesn't touch the keyboard.
                    scroll.scrollTo(SignInOptionsView.emailID, anchor: UnitPoint(x: 0.5, y: 0.96))
                }
            }
        }
    }
}

/// "By continuing, you agree to our Terms of Service and have read the
/// Privacy Policy." Small gray print; the links are underlined when the
/// owner has set their URLs, plain text until then.
struct TermsLine: View {
    private let legal = LegalLinks.current

    var body: some View {
        Text(Self.text(terms: legal.terms, privacy: legal.privacy))
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
            .tint(BindleColor.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("signIn.terms")
    }

    static func text(terms: URL?, privacy: URL?) -> AttributedString {
        var line = AttributedString("By continuing, you agree to our ")
        line += link("Terms of Service", terms)
        line += AttributedString(" and have read the ")
        line += link("Privacy Policy", privacy)
        line += AttributedString(".")
        return line
    }

    private static func link(_ title: String, _ url: URL?) -> AttributedString {
        var part = AttributedString(title)
        part.underlineStyle = .single
        if let url { part.link = url }
        return part
    }
}

/// A full-width, square-cornered sign-in button on a quiet fill, no outline:
/// icon pinned left, title centered.
struct SignInRowLabel<Icon: View>: View {
    let title: String
    @ViewBuilder var icon: Icon

    var body: some View {
        ZStack {
            Text(title)
                .font(BindleFont.body(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, BindleSpacing.xl)
            HStack {
                icon
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Spacer()
            }
            .padding(.leading, BindleSpacing.md)
        }
        .foregroundStyle(BindleColor.ink)
        .padding(.vertical, BindleSpacing.xs)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(BindleColor.quietFill)
        .contentShape(Rectangle())
    }
}
