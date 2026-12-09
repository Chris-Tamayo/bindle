import XCTest
@testable import Bindle

@MainActor
final class AuthServiceTests: XCTestCase {
    private let userID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private var http: SupabaseHTTP!

    override func setUp() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        http = SupabaseHTTP(
            baseURL: URL(string: "https://example.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config)
        )
    }

    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    private func tokenJSON(access: String = "access-1", expiresIn: Int = 3600) -> Data {
        Data("""
        {"access_token":"\(access)","refresh_token":"refresh-1","expires_in":\(expiresIn),
         "token_type":"bearer","user":{"id":"\(userID.uuidString)"}}
        """.utf8)
    }

    /// Built outside the main actor: URL loading calls the handler on its own thread.
    private nonisolated static func route(_ handler: @escaping @Sendable (URLRequest) -> (Int, Data)) {
        StubURLProtocol.handler = { request in
            let (status, data) = handler(request)
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, data)
        }
    }

    private func route(_ handler: @escaping @Sendable (URLRequest) -> (Int, Data)) {
        Self.route(handler)
    }

    func testSignInWithAppleStoresSessionAndLoadsProfile() async throws {
        let token = tokenJSON()
        let profile = Data(#"{"id":"\#(userID.uuidString)","username":null,"is_pro":false}"#.utf8)
        route { request in
            request.url!.path.hasSuffix("/token") ? (200, token) : (200, profile)
        }
        let store = MemorySessionStore()
        let auth = AuthService(http: http, store: store)
        XCTAssertEqual(auth.state, .signedOut)

        try await auth.signInWithApple(idToken: "apple-token", rawNonce: "nonce")

        XCTAssertEqual(auth.session?.userID, userID)
        XCTAssertEqual(store.load()?.accessToken, "access-1")
        XCTAssertEqual(auth.profile?.username, nil)
        XCTAssertTrue(auth.needsUsername)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/my_profile")
    }

    func testRestoresSessionFromStore() {
        let session = AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: userID)
        let auth = AuthService(http: http, store: MemorySessionStore(session))
        XCTAssertEqual(auth.session, session)
    }

    func testExpiringTokenIsRefreshed() async throws {
        let token = tokenJSON(access: "access-2")
        route { _ in (200, token) }
        let expired = AuthSession(accessToken: "old", refreshToken: "r", expiresAt: Date().addingTimeInterval(10), userID: userID)
        let auth = AuthService(http: http, store: MemorySessionStore(expired))
        let accessToken = try await auth.validAccessToken()
        XCTAssertEqual(accessToken, "access-2")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.query, "grant_type=refresh_token")
    }

    func testRevokedRefreshSignsOut() async {
        route { _ in (400, Data(#"{"error_description":"Invalid Refresh Token"}"#.utf8)) }
        let expired = AuthSession(accessToken: "old", refreshToken: "r", expiresAt: .distantPast, userID: userID)
        let store = MemorySessionStore(expired)
        let auth = AuthService(http: http, store: store)
        do {
            _ = try await auth.validAccessToken()
            XCTFail("expected unauthorized")
        } catch {
            XCTAssertEqual(error as? SupabaseError, .unauthorized)
        }
        XCTAssertEqual(auth.state, .signedOut)
        XCTAssertNil(store.load())
    }

    func testUsernameErrorsComeFromServer() async {
        route { _ in (400, Data(#"{"code":"P0001","message":"That username is taken."}"#.utf8)) }
        let session = AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: userID)
        let auth = AuthService(http: http, store: MemorySessionStore(session))
        do {
            try await auth.claimUsername("ash")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? SupabaseError, .message("That username is taken."))
        }
    }

    func testDeleteAccountSignsOut() async throws {
        route { _ in (204, Data()) }
        let session = AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: userID)
        let store = MemorySessionStore(session)
        let auth = AuthService(http: http, store: store)
        try await auth.deleteAccount()
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/delete_my_account")
        XCTAssertEqual(auth.state, .signedOut)
        XCTAssertNil(store.load())
    }

    func testUnavailableWithoutBackend() async {
        let auth = AuthService(http: nil, store: MemorySessionStore())
        XCTAssertFalse(auth.isAvailable)
        do {
            try await auth.signInWithApple(idToken: "t", rawNonce: "n")
            XCTFail("expected an error")
        } catch {
            XCTAssertNotNil(error as? SupabaseError)
        }
    }

    func testNonceHashIsSHA256Hex() {
        XCTAssertEqual(AppleNonce.sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(AppleNonce.random().count, 32)
    }

    func testPostgresDatesParse() {
        XCTAssertNotNil(SupabaseDate.parse("2026-12-09T10:00:00+00:00"))
        XCTAssertNotNil(SupabaseDate.parse("2026-12-09T10:00:00.123456+00:00"))
        XCTAssertNotNil(SupabaseDate.parse("2026-12-09T10:00:00.5Z"))
        XCTAssertNil(SupabaseDate.parse("yesterday"))
    }

    func testDisclaimerReadsAsOneSentence() {
        let text = ProfileView.disclaimer
        XCTAssertFalse(text.contains("\\"), "A doubled line-continuation shows a stray backslash")
        XCTAssertFalse(text.contains("\n"))
        XCTAssertTrue(text.contains("sponsored by Nintendo"))
    }
}
