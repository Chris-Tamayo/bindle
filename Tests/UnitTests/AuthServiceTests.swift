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

    func testPKCEChallengeMatchesRFC7636() {
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        XCTAssertEqual(pkce.challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        XCTAssertEqual(PKCE.make().verifier.count, 64)
    }

    func testGoogleSignInURLUsesPKCE() throws {
        let auth = AuthService(http: http, store: MemorySessionStore())
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        let url = try auth.oauthURL(provider: "google", pkce: pkce)
        let items = Dictionary(
            uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
                .map { ($0.name, $0.value ?? "") }
        )
        XCTAssertEqual(url.path, "/auth/v1/authorize")
        XCTAssertEqual(items["provider"], "google")
        XCTAssertEqual(items["redirect_to"], "bindle://auth-callback")
        XCTAssertEqual(items["code_challenge"], "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        XCTAssertEqual(items["code_challenge_method"], "s256")
    }

    func testOAuthCallbackCodeIsExchanged() async throws {
        let token = tokenJSON()
        let profile = Data(#"{"id":"\#(userID.uuidString)","username":"ash","is_pro":false}"#.utf8)
        route { request in
            request.url!.path.hasSuffix("/token") ? (200, token) : (200, profile)
        }
        let auth = AuthService(http: http, store: MemorySessionStore())
        let pkce = PKCE(verifier: "verifier-1")
        try await auth.finishOAuth(callback: URL(string: "bindle://auth-callback?code=abc")!, pkce: pkce)
        XCTAssertEqual(auth.session?.userID, userID)
        XCTAssertEqual(auth.profile?.username, "ash")
    }

    func testOAuthCallbackErrorThrows() async {
        let auth = AuthService(http: http, store: MemorySessionStore())
        do {
            try await auth.finishOAuth(
                callback: URL(string: "bindle://auth-callback?error=access_denied&error_description=Denied")!,
                pkce: PKCE.make()
            )
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? SupabaseError, .message("Denied"))
        }
        XCTAssertNil(auth.session)
    }

    func testEmailCodeSendsThenVerifies() async throws {
        let token = tokenJSON()
        route { request in
            switch request.url!.path {
            case "/auth/v1/otp": (200, Data("{}".utf8))
            case "/auth/v1/verify": (200, token)
            default: (200, Data(#"{"id":"11111111-1111-1111-1111-111111111111","is_pro":false}"#.utf8))
            }
        }
        let auth = AuthService(http: http, store: MemorySessionStore())
        try await auth.sendEmailCode(to: "  Ash@Example.com ")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/auth/v1/otp")
        let sent = try JSONSerialization.jsonObject(with: StubURLProtocol.lastBody ?? Data()) as? [String: Any]
        XCTAssertEqual(sent?["email"] as? String, "ash@example.com")

        try await auth.verifyEmailCode("123 456", email: "ash@example.com")
        XCTAssertEqual(auth.session?.userID, userID)
    }

    func testEmailCheck() {
        XCTAssertTrue(AuthService.isPlausibleEmail("ash@pallet.town"))
        XCTAssertFalse(AuthService.isPlausibleEmail("ash@pallet"))
        XCTAssertFalse(AuthService.isPlausibleEmail("ash pallet@town.com"))
        XCTAssertFalse(AuthService.isPlausibleEmail(""))
    }

    func testFreeProIsRememberedOfflineAndForgottenOnSignOut() async throws {
        let suite = "ProGrantTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let grants = ProGrantStore(defaults: defaults)
        let session = AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: userID)
        let store = MemorySessionStore(session)
        func launch() -> AuthService {
            AuthService(http: http, backend: SupabaseAuthBackend(http: http), store: store, grants: grants)
        }
        let id = userID.uuidString
        route { _ in (200, Data(#"{"id":"\#(id)","is_pro":true,"pro_until":"2099-12-23T12:00:00+00:00"}"#.utf8)) }
        let first = launch()
        XCTAssertNil(first.proGrant)
        try await first.loadProfile()
        XCTAssertEqual(first.proGrant?.until, Date(timeIntervalSince1970: 4_101_710_400))

        // Relaunched with no connection.
        route { _ in (500, Data()) }
        let second = launch()
        XCTAssertEqual(second.proGrant, first.proGrant)
        try? await second.loadProfile()
        XCTAssertEqual(second.proGrant, first.proGrant)
        XCTAssertNil(grants.load(for: UUID()), "another account doesn't get it")

        // Ended on the server.
        route { _ in (200, Data(#"{"id":"\#(id)","is_pro":false}"#.utf8)) }
        try await second.loadProfile()
        XCTAssertNil(second.proGrant)
        XCTAssertNil(launch().proGrant)

        // No end date, then signed out.
        route { _ in (200, Data(#"{"id":"\#(id)","is_pro":true,"pro_until":null}"#.utf8)) }
        try await second.loadProfile()
        XCTAssertEqual(second.proGrant, ProGrant(userID: userID, until: nil))
        await second.signOut()
        XCTAssertNil(second.proGrant)
        XCTAssertNil(grants.load(for: userID))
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
        let text = SettingsView.disclaimer
        XCTAssertFalse(text.contains("\\"), "A doubled line-continuation shows a stray backslash")
        XCTAssertFalse(text.contains("\n"))
        XCTAssertTrue(text.contains("sponsored by Nintendo"))
    }
}
