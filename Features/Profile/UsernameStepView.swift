import SwiftUI

/// The last step of signing in to an account without a username (Chris,
/// 2026-12-22). `SignInOptionsView` shows it in place of the sign-in buttons.
/// There's no skip until a save fails for a reason a different name can't fix.
struct UsernameStepView: View {
    @Environment(AuthService.self) private var auth
    @State private var username = ""
    @State private var errorText: String?
    @State private var isSaving = false
    @State private var canSkip = false
    @FocusState private var isFocused: Bool

    private var canSave: Bool {
        !isSaving && username.trimmingCharacters(in: .whitespaces).count >= 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                Text("Choose a username")
                    .font(BindleFont.title)
                    .tracking(BindleTracking.title)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("It's shown on pages you publish. \(UsernameRules.hint)")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            TextField("Username", text: $username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { save() }
                .focused($isFocused)
                .padding(BindleSpacing.sm)
                .background(BindleColor.surface)
                .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
                .accessibilityIdentifier("signIn.username.field")
            if let errorText {
                Label(errorText, systemImage: "exclamationmark.circle")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("signIn.username.error")
            }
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
        .onAppear { isFocused = true }
    }

    private func save() {
        guard canSave else { return }
        if let problem = UsernameRules.problem(with: username) {
            errorText = problem
            UIAccessibility.post(notification: .announcement, argument: problem)
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await auth.claimUsername(username)
            } catch {
                let message = UsernameView.message(for: error)
                errorText = message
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

/// Closes a sign-in sheet once they're in and past the username step, and
/// keeps a swipe from closing it while that step is up.
private struct ClosesAfterSignIn: ViewModifier {
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(auth.isChoosingUsername)
            .onChange(of: auth.isSigningIn) { _, isSigningIn in
                if !isSigningIn { dismiss() }
            }
    }
}

extension View {
    func closesAfterSignIn() -> some View { modifier(ClosesAfterSignIn()) }
}
