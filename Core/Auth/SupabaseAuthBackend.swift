import Foundation

/// Sessions from Supabase Auth (GoTrue): Apple's native token, Google through
/// PKCE, emailed codes.
struct SupabaseAuthBackend: AuthBackend {
    let http: SupabaseHTTP

    var usesNativeApple: Bool { true }

    func signInWithApple(idToken: String, rawNonce: String, now: Date) async throws -> AuthSession {
        let data = try await http.post(
            "auth/v1/token",
            query: [URLQueryItem(name: "grant_type", value: "id_token")],
            json: ["provider": "apple", "id_token": idToken, "nonce": rawNonce]
        )
        return try AuthSession.from(tokenResponse: data, now: now)
    }

    /// The Supabase page that starts an OAuth sign-in (PKCE flow).
    func oauthURL(provider: String, pkce: PKCE) throws -> URL {
        var components = URLComponents(url: http.baseURL.appending(path: "auth/v1/authorize"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "provider", value: provider),
            URLQueryItem(name: "redirect_to", value: AuthService.oauthRedirect),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "s256"),
        ]
        guard let url = components?.url else { throw SupabaseError.invalidResponse }
        return url
    }

    func finishOAuth(code: String, pkce: PKCE, now: Date) async throws -> AuthSession {
        let data = try await http.post(
            "auth/v1/token",
            query: [URLQueryItem(name: "grant_type", value: "pkce")],
            json: ["auth_code": code, "code_verifier": pkce.verifier]
        )
        return try AuthSession.from(tokenResponse: data, now: now)
    }

    func sendEmailCode(to email: String) async throws -> EmailCodeChallenge {
        _ = try await http.post("auth/v1/otp", json: ["email": email, "create_user": true])
        return .plain
    }

    func verifyEmailCode(_ code: String, email: String, challenge: EmailCodeChallenge, now: Date) async throws -> AuthSession {
        let data = try await http.post("auth/v1/verify", json: ["type": "email", "email": email, "token": code])
        return try AuthSession.from(tokenResponse: data, now: now)
    }

    func refresh(_ session: AuthSession, now: Date) async throws -> AuthSession {
        do {
            let data = try await http.post(
                "auth/v1/token",
                query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
                json: ["refresh_token": session.refreshToken]
            )
            return try AuthSession.from(tokenResponse: data, now: now)
        } catch SupabaseError.message {
            throw SupabaseError.unauthorized
        }
    }

    func signOut(_ session: AuthSession) async {
        _ = try? await http.post("auth/v1/logout", json: [:], bearer: session.accessToken)
    }

    /// `delete_my_account` already removed the auth user.
    func deleteUser(_ session: AuthSession) async throws {}
}
