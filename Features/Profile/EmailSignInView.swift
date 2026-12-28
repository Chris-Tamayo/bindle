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
    @FocusState private var isCodeFocused: Bool

    var body: some View {
        VStack(spacing: BindleSpacing.xs) {
            if !isExpanded {
                Button {
                    isExpanded = true
                } label: {
                    SignInRowLabel(title: "Continue with Email") {
                        Image(systemName: "envelope").resizable().scaledToFit()
                    }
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
                    .foregroundStyle(BindleColor.error)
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
                .background(BindleColor.surface)
                .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: BindleMetrics.hairlineWidth))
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
                .buttonStyle(PlainTextButtonStyle())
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
                .background(BindleColor.surface)
                .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: BindleMetrics.hairlineWidth))
                .accessibilityIdentifier("signIn.email.code")
                .focused($isCodeFocused)
                // Keeps the keyboard up from the email step, so the page stays put.
                .onAppear { isCodeFocused = true }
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
        } catch SupabaseError.unreachable {
            errorText = "Can't reach \(AppBrand.name) right now. Try again in a moment."
        } catch {
            errorText = "Couldn't send the code. Check the address, wait a minute and try again."
        }
    }

    private func verify(_ address: String) async {
        isWorking = true
        errorText = nil
        // Otherwise the number pad comes back for a moment as the username step closes.
        isCodeFocused = false
        defer {
            isWorking = false
            isCodeFocused = errorText != nil
        }
        do {
            try await auth.verifyEmailCode(code, email: address)
        } catch SupabaseError.offline {
            errorText = "You're offline. Connect and try again."
        } catch SupabaseError.unreachable {
            errorText = "Can't reach \(AppBrand.name) right now. Try again in a moment."
        } catch {
            errorText = "That code didn't work. Check it, or send a new one."
        }
    }
}
