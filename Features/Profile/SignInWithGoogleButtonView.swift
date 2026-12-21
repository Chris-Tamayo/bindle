import AuthenticationServices
import SwiftUI

/// Sign in with Google through Supabase Auth or Cognito (OAuth with PKCE) in a
/// private browser sheet. No Google SDK: the auth backend holds the Google client.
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
            }
        }
    }

    private func signIn() async {
        isWorking = true
        defer { isWorking = false }
        errorText = await Self.webSignIn(provider: "google", name: "Google", auth: auth, session: webAuthenticationSession)
    }

    /// Runs an OAuth sign-in (PKCE) in a private browser sheet. Returns the
    /// error to show, or nil when it worked or the person backed out.
    static func webSignIn(provider: String, name: String, auth: AuthService, session: WebAuthenticationSession) async -> String? {
        let pkce = PKCE.make()
        do {
            let url = try auth.oauthURL(provider: provider, pkce: pkce)
            let callback = try await session.authenticate(
                using: url,
                callbackURLScheme: AuthService.oauthCallbackScheme,
                preferredBrowserSession: .ephemeral
            )
            try await auth.finishOAuth(callback: callback, pkce: pkce)
            return nil
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return nil
        } catch SupabaseError.offline {
            return "You're offline. Connect and try again."
        } catch {
            return "Couldn't sign in with \(name) right now. Try again in a moment."
        }
    }
}
