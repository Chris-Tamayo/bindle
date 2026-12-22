import SwiftUI

/// The sign-in block, then the username step for an account without one: an optional title, a line on why, full-width outlined
/// buttons with the icon on the left (Google, Apple, Email), then the terms line.
/// Left-aligned like every other block in the app (owner, 2026-12-11: centered
/// text next to left-aligned screens "looks like two different apps").
struct SignInOptionsView: View {
    var title: String?
    var subtitle: String?
    @Environment(AuthService.self) private var auth

    var body: some View {
        Group {
            if auth.isChoosingUsername { UsernameStepView() } else { options }
        }
        .frame(maxWidth: 480, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        // In a List row the stack otherwise gets a row height that clips its text (audit).
        .fixedSize(horizontal: false, vertical: true)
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
                EmailSignInView()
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

/// A full-width, square-cornered, 1pt outlined sign-in button: icon pinned
/// left, title centered.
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
        .background(BindleColor.surface)
        .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: BindleMetrics.hairlineWidth))
        .contentShape(Rectangle())
    }
}
