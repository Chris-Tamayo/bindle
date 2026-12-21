import Foundation

/// Who issues sessions: Supabase Auth (GoTrue) today, Amazon Cognito after the
/// AWS move. `AuthService` keeps the session, profile and UI contract; a
/// backend only turns sign-in steps into an `AuthSession`.
protocol AuthBackend: Sendable {
    /// Apple uses the native sheet and `signInWithApple`; otherwise Apple goes
    /// through `oauthURL(provider: "apple")` like Google.
    var usesNativeApple: Bool { get }

    func signInWithApple(idToken: String, rawNonce: String, now: Date) async throws -> AuthSession
    func oauthURL(provider: String, pkce: PKCE) throws -> URL
    func finishOAuth(code: String, pkce: PKCE, now: Date) async throws -> AuthSession

    /// Emails a one-time code, making the account on first use. The result
    /// is handed back to `verifyEmailCode`.
    func sendEmailCode(to email: String) async throws -> EmailCodeChallenge
    func verifyEmailCode(_ code: String, email: String, challenge: EmailCodeChallenge, now: Date) async throws -> AuthSession

    /// A fresh session. Throws `SupabaseError.unauthorized` when the refresh
    /// token is no longer accepted.
    func refresh(_ session: AuthSession, now: Date) async throws -> AuthSession
    func signOut(_ session: AuthSession) async
    /// Removes the sign-in account itself, after the app data is deleted.
    func deleteUser(_ session: AuthSession) async throws
}

/// What a backend needs to finish an email code sign-in.
enum EmailCodeChallenge: Equatable, Sendable {
    /// Supabase: nothing, the email is enough.
    case plain
    /// Cognito: a new account, confirmed with the code.
    case confirmSignUp
    /// Cognito: an existing account, mid sign-in.
    case signIn(session: String)
}
