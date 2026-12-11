import AuthenticationServices
import SwiftUI

/// Sign in with Google through Supabase Auth (OAuth with PKCE) in a private
/// browser sheet. No Google SDK: Supabase holds the Google client.
struct SignInWithGoogleButtonView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var errorText: String?
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: BindleSpacing.xs) {
            Button {
                Task { await signIn() }
            } label: {
                SignInRowLabel(title: "Continue with Google") {
                    Image("GoogleG").resizable().scaledToFit()
                }
            }
            .buttonStyle(.plain)
            .disabled(isWorking || !auth.isAvailable)
            .accessibilityIdentifier("signIn.google")

            if let errorText {
                Text(errorText)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.error)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func signIn() async {
        isWorking = true
        defer { isWorking = false }
        let pkce = PKCE.make()
        do {
            let url = try auth.oauthURL(provider: "google", pkce: pkce)
            let callback = try await webAuthenticationSession.authenticate(
                using: url,
                callbackURLScheme: AuthService.oauthCallbackScheme,
                preferredBrowserSession: .ephemeral
            )
            try await auth.finishOAuth(callback: callback, pkce: pkce)
            errorText = nil
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch SupabaseError.offline {
            errorText = "You're offline. Connect and try again."
        } catch {
            errorText = "Couldn't sign in with Google right now. Try again in a moment."
        }
    }
}
