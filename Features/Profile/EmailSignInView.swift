import SwiftUI

/// Sign in with an emailed one-time code: no password (owner, 2026-12-10).
/// Starts as a button; expands to the email field, then the code field.
struct EmailSignInView: View {
    @Environment(AuthService.self) private var auth
    @State private var isExpanded = false
    @State private var email = ""
    @State private var code = ""
    @State private var sentTo: String?
    @State private var errorText: String?
    @State private var isWorking = false
    @FocusState private var isEmailFocused: Bool

    var body: some View {
        VStack(spacing: BindleSpacing.xs) {
            if !isExpanded {
                Button {
                    isExpanded = true
                } label: {
                    HStack(spacing: BindleSpacing.xs) {
                        Image(systemName: "envelope")
                            .accessibilityHidden(true)
                        Text("Sign in with email")
                            .font(BindleFont.body(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(BindleColor.ink)
                    .padding(.horizontal, BindleSpacing.md)
                    .padding(.vertical, BindleSpacing.xs)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .overlay(SignInButtonShape().strokeBorder(BindleColor.secondaryInk.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .disabled(!auth.isAvailable)
                .accessibilityIdentifier("signIn.email")
            } else if let sentTo {
                codeStep(sentTo)
            } else {
                emailStep
            }
            if let errorText {
                Text(errorText)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit { Task { await send() } }
                .padding(BindleSpacing.sm)
                .background(BindleColor.surface, in: RoundedRectangle(cornerRadius: BindleRadius.slot))
                .overlay(RoundedRectangle(cornerRadius: BindleRadius.slot).strokeBorder(BindleColor.hairline))
                .accessibilityIdentifier("signIn.email.field")
                .focused($isEmailFocused)
                .onAppear { isEmailFocused = true }
            HStack {
                Button("Email me a code") { Task { await send() } }
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .disabled(isWorking || !AuthService.isPlausibleEmail(email))
                    .accessibilityIdentifier("signIn.email.send")
                Spacer()
                // Back to the three sign-in buttons.
                Button("Cancel") {
                    isExpanded = false
                    email = ""
                    errorText = nil
                }
                .font(BindleFont.meta)
                .accessibilityIdentifier("signIn.email.cancel")
            }
        }
    }

    private func codeStep(_ address: String) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("We sent a 6-digit code to \(address).")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
            TextField("Code", text: $code)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .font(BindleFont.body.monospacedDigit())
                .padding(BindleSpacing.sm)
                .background(BindleColor.surface, in: RoundedRectangle(cornerRadius: BindleRadius.slot))
                .overlay(RoundedRectangle(cornerRadius: BindleRadius.slot).strokeBorder(BindleColor.hairline))
                .accessibilityIdentifier("signIn.email.code")
            HStack {
                Button("Sign in") { Task { await verify(address) } }
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .disabled(isWorking || code.filter(\.isNumber).count < 6)
                    .accessibilityIdentifier("signIn.email.verify")
                Spacer()
                Button("Use a different email") {
                    sentTo = nil
                    code = ""
                    errorText = nil
                }
                .font(BindleFont.meta)
            }
        }
    }

    private func send() async {
        guard AuthService.isPlausibleEmail(email), !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await auth.sendEmailCode(to: email)
            sentTo = AuthService.normalizedEmail(email)
            errorText = nil
        } catch SupabaseError.offline {
            errorText = "You're offline. Connect and try again."
        } catch {
            errorText = "Couldn't send the code. Check the address, wait a minute and try again."
        }
    }

    private func verify(_ address: String) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await auth.verifyEmailCode(code, email: address)
            errorText = nil
        } catch SupabaseError.offline {
            errorText = "You're offline. Connect and try again."
        } catch {
            errorText = "That code didn't work. Check it, or send a new one."
        }
    }
}
