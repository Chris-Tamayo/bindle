import AuthenticationServices
import SwiftUI
import UIKit

/// "Continue with Apple" in the same outlined style as the other sign-in
/// buttons (a custom Sign in with Apple button: Apple logo plus "Continue
/// with Apple", per the Human Interface Guidelines). Native sheet with Supabase
/// Auth; Cognito builds open Apple's web sign-in instead.
struct SignInWithAppleButtonView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var request = AppleSignInRequest()
    @State private var errorText: String?
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: BindleSpacing.xs) {
            Button {
                Task { await signIn() }
            } label: {
                SignInRowLabel(title: "Continue with Apple") {
                    Image(systemName: "apple.logo").resizable().scaledToFit()
                }
            }
            .buttonStyle(.plain)
            .disabled(isWorking || !auth.isAvailable)
            .accessibilityIdentifier("signIn.apple")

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
        // Cognito takes Apple only through its own sign-in page, like Google.
        guard auth.usesNativeApple else {
            errorText = await SignInWithGoogleButtonView.webSignIn(
                provider: "apple", name: "Apple", auth: auth, session: webAuthenticationSession
            )
            return
        }
        let rawNonce = AppleNonce.random()
        let authorization: ASAuthorization
        do {
            authorization = try await request.run(nonceHash: AppleNonce.sha256(rawNonce))
        } catch {
            // Closing Apple's sheet, or its "Sign in to your Apple Account"
            // prompt (which reports .unknown), is the person backing out.
            let code = (error as? ASAuthorizationError)?.code
            if code != .canceled && code != .unknown {
                errorText = "Sign in with Apple didn't finish. Try again."
            }
            return
        }
        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let token = String(data: tokenData, encoding: .utf8)
        else {
            errorText = "Apple didn't return a sign-in token. Try again."
            return
        }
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

/// Runs one Sign in with Apple request and hands back the result.
@MainActor
final class AppleSignInRequest: NSObject {
    private var controller: ASAuthorizationController?
    private var continuation: CheckedContinuation<ASAuthorization, Error>?

    func run(nonceHash: String) async throws -> ASAuthorization {
        let appleRequest = ASAuthorizationAppleIDProvider().createRequest()
        appleRequest.requestedScopes = []
        appleRequest.nonce = nonceHash
        let controller = ASAuthorizationController(authorizationRequests: [appleRequest])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    fileprivate func finish(_ result: Result<ASAuthorization, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }
}

extension AppleSignInRequest: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    nonisolated func authorizationController(
        controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        MainActor.assumeIsolated { finish(.success(authorization)) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error)) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
