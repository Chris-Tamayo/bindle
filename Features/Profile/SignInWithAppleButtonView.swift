import AuthenticationServices
import SwiftUI

/// Apple's sign-in button wired to Supabase Auth. Shows errors inline.
struct SignInWithAppleButtonView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.colorScheme) private var colorScheme
    @State private var rawNonce = ""
    @State private var errorText: String?
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: BindleSpacing.xs) {
            SignInWithAppleButton(.signIn) { request in
                rawNonce = AppleNonce.random()
                request.requestedScopes = []
                request.nonce = AppleNonce.sha256(rawNonce)
            } onCompletion: { result in
                handle(result)
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            // The button keeps its first style; rebuild it when light/dark changes.
            .id(colorScheme)
            .frame(height: 50)
            .clipShape(Capsule())
            .disabled(isWorking || !auth.isAvailable)

            if !auth.isAvailable {
                Text("Sign-in isn't set up in this build yet.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let errorText {
                Text(errorText)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                errorText = "Sign in with Apple didn't finish. Try again."
            }
        case .success(let authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let tokenData = credential.identityToken,
                let token = String(data: tokenData, encoding: .utf8)
            else {
                errorText = "Apple didn't return a sign-in token. Try again."
                return
            }
            isWorking = true
            Task {
                defer { isWorking = false }
                do {
                    try await auth.signInWithApple(idToken: token, rawNonce: rawNonce)
                    errorText = nil
                } catch SupabaseError.offline {
                    errorText = "You're offline. Connect and try again."
                } catch {
                    errorText = "Couldn't sign in right now. Try again in a moment."
                }
            }
        }
    }
}
