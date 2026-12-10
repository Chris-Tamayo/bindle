import CryptoKit
import Foundation
import Security

/// A Supabase auth session for the signed-in user.
struct AuthSession: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userID: UUID

    func isExpiring(at now: Date = .now, margin: TimeInterval = 60) -> Bool {
        expiresAt.timeIntervalSince(now) < margin
    }

    /// Parses GoTrue's token response.
    static func from(tokenResponse data: Data, now: Date = .now) throws -> AuthSession {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let response = try? decoder.decode(TokenResponse.self, from: data) else {
            throw SupabaseError.invalidResponse
        }
        return AuthSession(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            expiresAt: now.addingTimeInterval(response.expiresIn),
            userID: response.user.id
        )
    }
}

/// GoTrue's token response.
private struct TokenResponse: Decodable {
    struct User: Decodable { let id: UUID }
    let accessToken: String
    let refreshToken: String
    let expiresIn: Double
    let user: User
}

/// Where the session is kept between launches.
protocol SessionStore: Sendable {
    func load() -> AuthSession?
    func save(_ session: AuthSession?)
}

/// Keychain storage, this device only, available after first unlock.
struct KeychainSessionStore: SessionStore {
    var service = "app.bindle.auth"
    var account = "session"

    func load() -> AuthSession? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(AuthSession.self, from: data)
    }

    func save(_ session: AuthSession?) {
        SecItemDelete(baseQuery as CFDictionary)
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        var item = baseQuery
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
}

/// In-memory storage for tests and UI tests.
final class MemorySessionStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var session: AuthSession?

    init(_ session: AuthSession? = nil) { self.session = session }

    func load() -> AuthSession? { lock.withLock { session } }
    func save(_ session: AuthSession?) { lock.withLock { self.session = session } }
}

/// Sign in with Apple nonce: the raw value goes to Supabase, its SHA-256 to Apple.
enum AppleNonce {
    static func random(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in charset.randomElement(using: &generator)! })
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// PKCE for Supabase OAuth (Sign in with Google): a random verifier and its
/// S256 challenge, base64url without padding (RFC 7636).
struct PKCE: Equatable, Sendable {
    let verifier: String
    var challenge: String { Self.challenge(for: verifier) }

    static func make() -> PKCE { PKCE(verifier: AppleNonce.random(length: 64)) }

    static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8)))
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
