import SwiftUI

/// The last step of signing in to an account without a username (Chris,
/// 2026-12-22): a full screen over the sign-in buttons that says whether a name
/// is free as it's typed, and never suggests one (Chris, 2026-12-28).
/// There's no skip until a save fails for a reason a different name can't fix.
struct UsernameStepView: View {
    @Environment(AuthService.self) private var auth
    /// Kept by the view under this one: a switch to dark mode or another text
    /// size rebuilds a full-screen cover and would clear a name kept here.
    @Binding var username: String
    @State private var check = UsernameCheck.typing
    /// A save that failed for a reason another name can't fix.
    @State private var saveError: String?
    @State private var isSaving = false
    @State private var canSkip = false
    @FocusState private var isFocused: Bool

    private var canSave: Bool { !isSaving && check.allowsSaving }

    private var fieldBorder: Color {
        if case .problem = check { return BindleColor.error }
        return isFocused ? BindleColor.ink : BindleColor.fieldBorder
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                ScrollView {
                    VStack(alignment: .leading, spacing: BindleSpacing.md) {
                        heading
                        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                            field
                            status
                        }
                    }
                    .modifier(StepColumn())
                    .padding(.top, BindleSpacing.lg)
                    .frame(minHeight: space.size.height, alignment: .top)
                }
                // When large text doesn't fit above the keyboard, the field and
                // its message stay in view, not the heading.
                .defaultScrollAnchor(.bottom)
                .scrollBounceBehavior(.basedOnSize)
            }
            actions
        }
        .background(BindleColor.background.ignoresSafeArea())
        .checksUsername($username, into: $check)
        .onAppear { isFocused = true }
        .onChange(of: username) { saveError = nil }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Choose a username")
                .font(BindleFont.screenTitle)
                .tracking(BindleFont.screenTitleTracking)
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text("It's shown on pages you publish.")
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var field: some View {
        UsernameField(prompt: "username", text: $username, isFocused: $isFocused, identifier: "signIn.username.field")
            .font(BindleFont.body)
            .submitLabel(.done)
            .onSubmit { save() }
            .disabled(isSaving)
            .background(BindleColor.surface)
            .overlay(Rectangle().strokeBorder(fieldBorder, lineWidth: isFocused ? 2 : BindleMetrics.hairlineWidth))
    }

    @ViewBuilder
    private var status: some View {
        if let saveError {
            Label(saveError, systemImage: "exclamationmark.circle")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.error)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("signIn.username.error")
        } else {
            UsernameStatusLine(check: check, username: username)
        }
    }

    /// Just above the keyboard.
    private var actions: some View {
        VStack(spacing: BindleSpacing.xs) {
            Button { save() } label: {
                Text(isSaving ? "Saving…" : "Continue").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            .disabled(!canSave)
            .accessibilityIdentifier("signIn.username.save")
            if canSkip {
                Button("Skip for now") { auth.skipUsername() }
                    .buttonStyle(PlainTextButtonStyle())
                    .disabled(isSaving)
                    .accessibilityIdentifier("signIn.username.skip")
            }
        }
        .modifier(StepColumn())
        .padding(.vertical, BindleSpacing.sm)
    }

    private func save() {
        guard canSave else {
            // The keyboard's Done closes it; the name still needs work, so keep typing.
            isFocused = true
            return
        }
        isSaving = true
        saveError = nil
        Task {
            defer { isSaving = false }
            do {
                try await auth.claimUsername(username)
            } catch SupabaseError.message(let message) {
                // Taken since the check, or blocked: another name fixes it.
                check = .problem(message)
                isFocused = true
            } catch {
                let message = UsernameView.message(for: error)
                saveError = message
                canSkip = canSkip || Self.allowsSkip(after: error)
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
    }

    /// "That username is taken" needs another name. Offline or a server
    /// problem isn't theirs to fix, so it must not hold them here.
    static func allowsSkip(after error: Error) -> Bool {
        if case SupabaseError.message = error { return false }
        return true
    }
}

/// The screen's margins and widest column.
private struct StepColumn: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 480, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, BindleSpacing.pageMargin)
    }
}

/// Closes a sign-in sheet, and the username step over it, once they're in and
/// have a username.
private struct ClosesAfterSignIn: ViewModifier {
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.onChange(of: auth.isSigningIn) { _, isSigningIn in
            if !isSigningIn { dismiss() }
        }
    }
}

extension View {
    func closesAfterSignIn() -> some View { modifier(ClosesAfterSignIn()) }
}
