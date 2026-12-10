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
                HStack(spacing: BindleSpacing.xs) {
                    Image("GoogleG")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                    Text("Sign in with Google")
                        .font(BindleFont.body(.medium))
                        .foregroundStyle(BindleColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, BindleSpacing.md)
                .padding(.vertical, BindleSpacing.xs)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(BindleColor.surface, in: SignInButtonShape())
                .overlay(SignInButtonShape().strokeBorder(BindleColor.secondaryInk.opacity(0.5)))
            }
            .buttonStyle(.plain)
            .disabled(isWorking || !auth.isAvailable)
            .accessibilityIdentifier("signIn.google")

            if let errorText {
                Text(errorText)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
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

/// Every way to sign in, stacked: Apple, Google, then an emailed code.
struct SignInOptionsView: View {
    var body: some View {
        VStack(spacing: BindleSpacing.sm) {
            SignInWithAppleButtonView()
            SignInWithGoogleButtonView()
            EmailSignInView()
        }
        // In a List row the stack otherwise gets a row height that clips its text (audit).
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A capsule at the normal 50pt height; at large text sizes, where the label
/// wraps and the button grows, the corners stay 25pt so they don't cut into the text.
struct SignInButtonShape: InsettableShape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: 25, style: .continuous).inset(by: inset).path(in: rect)
    }

    func inset(by amount: CGFloat) -> SignInButtonShape {
        SignInButtonShape(inset: inset + amount)
    }
}
