import Foundation
import Observation

/// The signed-in user's public profile fields the app needs.
struct UserProfile: Decodable, Equatable, Sendable {
    let id: UUID
    let username: String?
    let isPro: Bool
    var isAdmin = false
    var suspendedUntil: Date?

    enum CodingKeys: String, CodingKey {
        case id, username
        case isPro = "is_pro"
        case isAdmin = "is_admin"
        case suspendedUntil = "suspended_until"
    }

    init(id: UUID, username: String?, isPro: Bool, isAdmin: Bool = false, suspendedUntil: Date? = nil) {
        self.id = id
        self.username = username
        self.isPro = isPro
        self.isAdmin = isAdmin
        self.suspendedUntil = suspendedUntil
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        username = try container.decodeIfPresent(String.self, forKey: .username)
        isPro = try container.decodeIfPresent(Bool.self, forKey: .isPro) ?? false
        isAdmin = try container.decodeIfPresent(Bool.self, forKey: .isAdmin) ?? false
        suspendedUntil = try container.decodeIfPresent(Date.self, forKey: .suspendedUntil)
    }
}

/// Sign in with Apple, Google or an emailed code through Supabase Auth, session refresh, username and
/// account deletion (PRD: accounts and sync). Accounts are optional: the app
/// asks only when the user publishes, likes, saves, syncs or restores Pro.
@MainActor
@Observable
final class AuthService {
    enum State: Equatable {
        case signedOut
        case signedIn(AuthSession)
    }

    private(set) var state: State
    private(set) var profile: UserProfile?

    private let http: SupabaseHTTP?
    private let store: SessionStore
    private let now: @Sendable () -> Date

    /// `http` is nil when this build has no backend; sign-in is then unavailable.
    init(http: SupabaseHTTP?, store: SessionStore, now: @escaping @Sendable () -> Date = { .now }) {
        self.http = http
        self.store = store
        self.now = now
        state = store.load().map(State.signedIn) ?? .signedOut
    }

    var isAvailable: Bool { http != nil }

    var session: AuthSession? {
        if case .signedIn(let session) = state { return session }
        return nil
    }

    var needsUsername: Bool { session != nil && profile != nil && profile?.username == nil }

    // MARK: Sign in / out

    /// Exchanges Apple's identity token for a Supabase session.
    func signInWithApple(idToken: String, rawNonce: String) async throws {
        let http = try requireHTTP()
        let data = try await http.post(
            "auth/v1/token",
            query: [URLQueryItem(name: "grant_type", value: "id_token")],
            json: ["provider": "apple", "id_token": idToken, "nonce": rawNonce]
        )
        try setSession(AuthSession.from(tokenResponse: data, now: now()))
        try? await loadProfile()
    }

    /// Where OAuth providers send the user back to. Must be listed in the
    /// Supabase project's Auth > URL Configuration > Redirect URLs.
    static let oauthCallbackScheme = "bindle"
    static let oauthRedirect = "bindle://auth-callback"

    /// The Supabase page that starts Sign in with Google (PKCE flow).
    func oauthURL(provider: String, pkce: PKCE) throws -> URL {
        let http = try requireHTTP()
        var components = URLComponents(url: http.baseURL.appending(path: "auth/v1/authorize"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "provider", value: provider),
            URLQueryItem(name: "redirect_to", value: Self.oauthRedirect),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "s256"),
        ]
        guard let url = components?.url else { throw SupabaseError.invalidResponse }
        return url
    }

    /// Finishes an OAuth sign-in from the callback URL Supabase redirected to.
    func finishOAuth(callback: URL, pkce: PKCE) async throws {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            let reason = items.first { $0.name == "error_description" }?.value
            throw SupabaseError.message(reason ?? "Sign-in didn't finish. Try again.")
        }
        let http = try requireHTTP()
        let data = try await http.post(
            "auth/v1/token",
            query: [URLQueryItem(name: "grant_type", value: "pkce")],
            json: ["auth_code": code, "code_verifier": pkce.verifier]
        )
        try setSession(AuthSession.from(tokenResponse: data, now: now()))
        try? await loadProfile()
    }

    /// Emails a one-time sign-in code (Supabase OTP). Creates the account on first use.
    func sendEmailCode(to email: String) async throws {
        let http = try requireHTTP()
        _ = try await http.post("auth/v1/otp", json: ["email": Self.normalizedEmail(email), "create_user": true])
    }

    /// Signs in with the code from the email.
    func verifyEmailCode(_ code: String, email: String) async throws {
        let http = try requireHTTP()
        let token = code.filter(\.isNumber)
        let data = try await http.post(
            "auth/v1/verify",
            json: ["type": "email", "email": Self.normalizedEmail(email), "token": token]
        )
        try setSession(AuthSession.from(tokenResponse: data, now: now()))
        try? await loadProfile()
    }

    static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Loose check before sending: something@something.tld, no spaces.
    static func isPlausibleEmail(_ email: String) -> Bool {
        normalizedEmail(email).range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }

    func signOut() async {
        if let http, let session {
            _ = try? await http.post("auth/v1/logout", json: [:], bearer: session.accessToken)
        }
        clear()
    }

    /// A non-expired access token, refreshing first if needed. Signs out if
    /// the refresh token was revoked.
    func validAccessToken() async throws -> String {
        guard let session else { throw SupabaseError.unauthorized }
        guard session.isExpiring(at: now()) else { return session.accessToken }
        let http = try requireHTTP()
        do {
            let data = try await http.post(
                "auth/v1/token",
                query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
                json: ["refresh_token": session.refreshToken]
            )
            let refreshed = try AuthSession.from(tokenResponse: data, now: now())
            setSession(refreshed)
            return refreshed.accessToken
        } catch SupabaseError.unauthorized {
            clear()
            throw SupabaseError.unauthorized
        } catch SupabaseError.message {
            clear()
            throw SupabaseError.unauthorized
        }
    }

    // MARK: Profile

    func loadProfile() async throws {
        let http = try requireHTTP()
        let data = try await http.rpc("my_profile", bearer: try await validAccessToken())
        profile = try SupabaseDate.decoder.decode(UserProfile.self, from: data)
    }

    /// Claims a username. Throws `SupabaseError.message` with a user-facing reason.
    func claimUsername(_ username: String) async throws {
        let http = try requireHTTP()
        _ = try await http.rpc("claim_username", ["desired": username], bearer: try await validAccessToken())
        try await loadProfile()
    }

    /// Deletes the account and everything in it on the server, then signs out.
    /// Local binders stay on this device.
    func deleteAccount() async throws {
        let http = try requireHTTP()
        _ = try await http.rpc("delete_my_account", bearer: try await validAccessToken())
        clear()
    }

    // MARK: Private

    private func requireHTTP() throws -> SupabaseHTTP {
        guard let http else { throw SupabaseError.message("Accounts aren't available in this build.") }
        return http
    }

    private func setSession(_ session: AuthSession) {
        store.save(session)
        state = .signedIn(session)
    }

    private func clear() {
        store.save(nil)
        state = .signedOut
        profile = nil
    }
}
