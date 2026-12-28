import Foundation
import Observation

/// The signed-in user's public profile fields the app needs.
struct UserProfile: Decodable, Equatable, Sendable {
    let id: UUID
    let username: String?
    let isPro: Bool
    /// When granted Pro ends; nil with `isPro` means no end date.
    var proUntil: Date?
    var isAdmin = false
    var suspendedUntil: Date?

    enum CodingKeys: String, CodingKey {
        case id, username
        case isPro = "is_pro"
        case proUntil = "pro_until"
        case isAdmin = "is_admin"
        case suspendedUntil = "suspended_until"
    }

    init(
        id: UUID, username: String?, isPro: Bool, proUntil: Date? = nil, isAdmin: Bool = false, suspendedUntil: Date? = nil
    ) {
        self.id = id
        self.username = username
        self.isPro = isPro
        self.proUntil = proUntil
        self.isAdmin = isAdmin
        self.suspendedUntil = suspendedUntil
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        username = try container.decodeIfPresent(String.self, forKey: .username)
        isPro = try container.decodeIfPresent(Bool.self, forKey: .isPro) ?? false
        proUntil = try container.decodeIfPresent(Date.self, forKey: .proUntil)
        isAdmin = try container.decodeIfPresent(Bool.self, forKey: .isAdmin) ?? false
        suspendedUntil = try container.decodeIfPresent(Date.self, forKey: .suspendedUntil)
    }
}

/// Sign in with Apple, Google or an emailed code, session refresh, username and
/// account deletion (PRD: accounts and sync). Accounts are optional: the app
/// asks only when the user publishes, likes, saves, syncs or restores Pro.
/// Sessions come from an `AuthBackend` (Supabase or Cognito); the profile
/// calls go to the API (`http`).
@MainActor
@Observable
final class AuthService {
    enum State: Equatable {
        case signedOut
        case signedIn(AuthSession)
    }

    private(set) var state: State
    private(set) var profile: UserProfile?
    /// Free Pro given to the signed-in account. Kept on the device, so it's
    /// known at launch and offline.
    private(set) var proGrant: ProGrant?
    /// Signed in, still finding out whether the account has a username.
    private(set) var isFinishingSignIn = false
    /// Just signed in to an account with no username: the sign-in screen asks for one.
    private(set) var isChoosingUsername = false

    private let http: SupabaseHTTP?
    private let backend: (any AuthBackend)?
    private let store: SessionStore
    private let grants: ProGrantStore?
    private let now: @Sendable () -> Date
    /// The email code in flight, by address.
    private var pendingEmail: (email: String, challenge: EmailCodeChallenge)?

    /// Supabase Auth on `http`. `http` is nil when this build has no backend;
    /// sign-in is then unavailable.
    convenience init(http: SupabaseHTTP?, store: SessionStore, now: @escaping @Sendable () -> Date = { .now }) {
        self.init(http: http, backend: http.map(SupabaseAuthBackend.init(http:)), store: store, now: now)
    }

    init(
        http: SupabaseHTTP?, backend: (any AuthBackend)?, store: SessionStore, grants: ProGrantStore? = nil,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.http = http
        self.backend = backend
        self.store = store
        self.now = now
        self.grants = grants
        let session = store.load()
        state = session.map(State.signedIn) ?? .signedOut
        proGrant = session.flatMap { grants?.load(for: $0.userID) }
    }

    var isAvailable: Bool { http != nil && backend != nil }

    /// Apple's native sheet (Supabase), or the web sign-in like Google (Cognito).
    var usesNativeApple: Bool { backend?.usesNativeApple ?? true }

    var session: AuthSession? {
        if case .signedIn(let session) = state { return session }
        return nil
    }

    /// Known to have no username. A profile that couldn't load isn't one.
    var needsUsername: Bool { session != nil && profile != nil && profile?.username == nil }

    /// Signed out, or signed in with the username step still to do. Screens
    /// keep showing `SignInOptionsView` until this is false.
    var isSigningIn: Bool { session == nil || isFinishingSignIn || isChoosingUsername }

    // MARK: Sign in / out

    /// Exchanges Apple's identity token for a session.
    func signInWithApple(idToken: String, rawNonce: String) async throws {
        try await signIn { try await $0.signInWithApple(idToken: idToken, rawNonce: rawNonce, now: $1) }
    }

    /// Where OAuth providers send the user back to (Supabase: Auth > URL
    /// Configuration > Redirect URLs; Cognito: the app client's callback URLs).
    static let oauthCallbackScheme = "bindle"
    static let oauthRedirect = "bindle://auth-callback"

    /// The page that starts Sign in with Google or Apple (PKCE flow).
    func oauthURL(provider: String, pkce: PKCE) throws -> URL {
        try requireBackend().oauthURL(provider: provider, pkce: pkce)
    }

    /// Finishes an OAuth sign-in from the callback URL.
    func finishOAuth(callback: URL, pkce: PKCE) async throws {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            let reason = items.first { $0.name == "error_description" }?.value
            throw SupabaseError.message(reason ?? "Sign-in didn't finish. Try again.")
        }
        try await signIn { try await $0.finishOAuth(code: code, pkce: pkce, now: $1) }
    }

    /// Emails a one-time sign-in code. Creates the account on first use.
    func sendEmailCode(to email: String) async throws {
        let email = Self.normalizedEmail(email)
        let challenge = try await requireBackend().sendEmailCode(to: email)
        pendingEmail = (email, challenge)
    }

    /// Signs in with the code from the email.
    func verifyEmailCode(_ code: String, email: String) async throws {
        let email = Self.normalizedEmail(email)
        let challenge = pendingEmail.flatMap { $0.email == email ? $0.challenge : nil } ?? .plain
        try await signIn { try await $0.verifyEmailCode(code.filter(\.isNumber), email: email, challenge: challenge, now: $1) }
        pendingEmail = nil
    }

    static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Loose check before sending: something@something.tld, no spaces.
    static func isPlausibleEmail(_ email: String) -> Bool {
        normalizedEmail(email).range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }

    func signOut() async {
        if let backend, let session { await backend.signOut(session) }
        clear()
    }

    /// A non-expired access token, refreshing first if needed. Signs out if
    /// the refresh token was revoked.
    func validAccessToken() async throws -> String {
        guard let session else { throw SupabaseError.unauthorized }
        guard session.isExpiring(at: now()) else { return session.accessToken }
        let backend = try requireBackend()
        do {
            let refreshed = try await backend.refresh(session, now: now())
            setSession(refreshed)
            return refreshed.accessToken
        } catch SupabaseError.unauthorized {
            clear()
            throw SupabaseError.unauthorized
        }
    }

    // MARK: Profile

    func loadProfile() async throws {
        let http = try requireHTTP()
        let user = session?.userID
        let data = try await http.rpc("my_profile", bearer: try await validAccessToken())
        let loaded = try SupabaseDate.decoder.decode(UserProfile.self, from: data)
        // Signed out, or in to another account, while it loaded.
        guard let user, session?.userID == user else { throw SupabaseError.unauthorized }
        profile = loaded
        setProGrant(loaded.isPro ? ProGrant(userID: user, until: loaded.proUntil) : nil)
    }

    /// Why the signed-in person can't have this username, in the server's words,
    /// or nil when it's free.
    func usernameProblem(_ username: String) async throws -> String? {
        let http = try requireHTTP()
        var params = ["candidate": UsernameRules.normalized(username)]
        params["for_user"] = profile?.id.uuidString
        let data = try await http.rpc("username_problem", params, bearer: try await validAccessToken())
        return try JSONDecoder().decode(String?.self, from: data)
    }

    /// Claims a username. Throws `SupabaseError.message` with a user-facing reason.
    func claimUsername(_ username: String) async throws {
        let http = try requireHTTP()
        _ = try await http.rpc("claim_username", ["desired": UsernameRules.normalized(username)], bearer: try await validAccessToken())
        // Claimed: the step is done even if the reload below fails.
        isChoosingUsername = false
        try await loadProfile()
    }

    /// Leaves the username step without one. Publishing asks again.
    func skipUsername() { isChoosingUsername = false }

    /// Deletes the account and everything in it on the server, then signs out.
    /// Local binders stay on this device.
    func deleteAccount() async throws {
        let http = try requireHTTP()
        _ = try await http.rpc("delete_my_account", bearer: try await validAccessToken())
        if let backend, let session { try? await backend.deleteUser(session) }
        clear()
    }

    // MARK: Private

    private func signIn(_ step: (any AuthBackend, Date) async throws -> AuthSession) async throws {
        let session = try await step(try requireBackend(), now())
        isFinishingSignIn = true
        defer { isFinishingSignIn = false }
        setSession(session)
        // Only a profile that loaded can say there's no username. If it
        // didn't load, let them in rather than ask someone who has one.
        guard (try? await loadProfile()) != nil else { return }
        isChoosingUsername = needsUsername
    }

    private func requireHTTP() throws -> SupabaseHTTP {
        guard let http else { throw Self.unavailable }
        return http
    }

    private func requireBackend() throws -> any AuthBackend {
        guard let backend, http != nil else { throw Self.unavailable }
        return backend
    }

    private static let unavailable = SupabaseError.message("Accounts aren't available in this build.")

    private func setProGrant(_ grant: ProGrant?) {
        proGrant = grant
        grants?.save(grant)
    }

    private func setSession(_ session: AuthSession) {
        if proGrant?.userID != session.userID { setProGrant(nil) }
        store.save(session)
        state = .signedIn(session)
    }

    private func clear() {
        store.save(nil)
        state = .signedOut
        profile = nil
        setProGrant(nil)
        isChoosingUsername = false
    }
}
