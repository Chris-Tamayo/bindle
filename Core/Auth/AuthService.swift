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

/// Sign in with Apple through Supabase Auth, session refresh, username and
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
