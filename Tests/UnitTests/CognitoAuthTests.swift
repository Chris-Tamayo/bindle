import XCTest
@testable import Bindle

@MainActor
final class CognitoAuthTests: XCTestCase {
    private let userID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let config = CognitoConfiguration(
        region: "us-east-1", clientID: "client-1", domain: "mybinder-dev.auth.us-east-1.amazoncognito.com"
    )
    private var http: SupabaseHTTP!
    private var backend: CognitoAuthBackend!

    override func setUp() {
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: sessionConfig)
        http = SupabaseHTTP(baseURL: URL(string: "https://example.supabase.co")!, anonKey: "anon", session: session)
        backend = CognitoAuthBackend(config: config, session: session)
    }

    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    private func auth(_ store: SessionStore = MemorySessionStore()) -> AuthService {
        AuthService(http: http, backend: backend, store: store)
    }

    /// A JWT whose payload carries the user's sub (the signature isn't read).
    private nonisolated static func jwt(sub: UUID) -> String {
        let payload = Data(#"{"sub":"\#(sub.uuidString.lowercased())","role":"authenticated"}"#.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "eyJhbGciOiJSUzI1NiJ9.\(payload).sig"
    }

    private nonisolated static func authResult(sub: UUID, refresh: Bool = true) -> Data {
        let refreshPart = refresh ? #","RefreshToken":"refresh-c""# : ""
        return Data(#"{"AuthenticationResult":{"AccessToken":"\#(jwt(sub: sub))","ExpiresIn":3600\#(refreshPart)}}"#.utf8)
    }

    private nonisolated static func error(_ type: String) -> (Int, Data) {
        (400, Data(#"{"__type":"\#(type)","message":"nope"}"#.utf8))
    }

    /// Routes by Cognito operation (X-Amz-Target) or URL path; records the operations called.
    private nonisolated static func route(_ handler: @escaping @Sendable (String) -> (Int, Data)) -> CallLog {
        let log = CallLog()
        StubURLProtocol.handler = { request in
            let target = request.value(forHTTPHeaderField: "X-Amz-Target")?.components(separatedBy: ".").last
            let operation = target ?? request.url!.path
            log.append(operation)
            let (status, data) = handler(operation)
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, data)
        }
        return log
    }

    private var profile: Data { Data(#"{"id":"\#(userID.uuidString)","username":"ash","is_pro":false}"#.utf8) }

    func testNewEmailSignsUpThenConfirmsWithTheCode() async throws {
        let (userID, profile) = (userID, profile)
        let log = Self.route { operation in
            switch operation {
            case "SignUp": (200, Data(#"{"UserConfirmed":false,"UserSub":"x"}"#.utf8))
            case "ConfirmSignUp": (200, Data(#"{"Session":"confirm-session"}"#.utf8))
            case "InitiateAuth": (200, Self.authResult(sub: userID))
            default: (200, profile)
            }
        }
        let auth = auth()
        try await auth.sendEmailCode(to: " Ash@Example.com ")
        try await auth.verifyEmailCode("123 456", email: "ash@example.com")

        XCTAssertEqual(log.calls, ["SignUp", "ConfirmSignUp", "InitiateAuth", "/rest/v1/rpc/my_profile"])
        XCTAssertEqual(auth.session?.userID, userID)
        XCTAssertEqual(auth.session?.refreshToken, "refresh-c")
        XCTAssertEqual(auth.profile?.username, "ash")
    }

    func testExistingEmailAnswersTheEmailOTPChallenge() async throws {
        let userID = userID
        let log = Self.route { operation in
            switch operation {
            case "SignUp": Self.error("UsernameExistsException")
            case "InitiateAuth": (200, Data(#"{"ChallengeName":"EMAIL_OTP","Session":"otp-session"}"#.utf8))
            case "RespondToAuthChallenge": (200, Self.authResult(sub: userID))
            default: (404, Data())
            }
        }
        let auth = auth()
        try await auth.sendEmailCode(to: "ash@example.com")
        let started = try JSONSerialization.jsonObject(with: StubURLProtocol.lastBody ?? Data()) as? [String: Any]
        XCTAssertEqual(started?["AuthFlow"] as? String, "USER_AUTH")
        XCTAssertEqual((started?["AuthParameters"] as? [String: String])?["PREFERRED_CHALLENGE"], "EMAIL_OTP")

        try await auth.verifyEmailCode("123456", email: "ash@example.com")
        XCTAssertEqual(Array(log.calls.prefix(3)), ["SignUp", "InitiateAuth", "RespondToAuthChallenge"])
        XCTAssertEqual(auth.session?.userID, userID)
    }

    func testUnconfirmedEmailGetsANewSignUpCode() async throws {
        let log = Self.route { operation in
            switch operation {
            case "SignUp": Self.error("UsernameExistsException")
            case "InitiateAuth": Self.error("UserNotConfirmedException")
            default: (200, Data("{}".utf8))
            }
        }
        try await auth().sendEmailCode(to: "ash@example.com")
        XCTAssertEqual(log.calls, ["SignUp", "InitiateAuth", "ResendConfirmationCode"])
    }

    func testWrongCodeShowsAMessageAndStaysSignedOut() async throws {
        _ = Self.route { operation in
            operation == "SignUp" ? (200, Data("{}".utf8)) : Self.error("CodeMismatchException")
        }
        let auth = auth()
        try await auth.sendEmailCode(to: "ash@example.com")
        do {
            try await auth.verifyEmailCode("000000", email: "ash@example.com")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? SupabaseError, .message("That code isn't right. Check the email and try again."))
        }
        XCTAssertNil(auth.session)
    }

    func testGoogleAndAppleUseTheManagedSignInWithPKCE() throws {
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        let auth = auth()
        XCTAssertFalse(auth.usesNativeApple)
        for (provider, idp) in [("google", "Google"), ("apple", "SignInWithApple")] {
            let url = try auth.oauthURL(provider: provider, pkce: pkce)
            let items = Dictionary(
                uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
                    .map { ($0.name, $0.value ?? "") }
            )
            XCTAssertEqual(url.host, "mybinder-dev.auth.us-east-1.amazoncognito.com")
            XCTAssertEqual(url.path, "/oauth2/authorize")
            XCTAssertEqual(items["identity_provider"], idp)
            XCTAssertEqual(items["client_id"], "client-1")
            XCTAssertEqual(items["redirect_uri"], "bindle://auth-callback")
            XCTAssertEqual(items["code_challenge"], "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
            XCTAssertEqual(items["code_challenge_method"], "S256")
        }
    }

    func testOAuthCodeIsExchangedAtTheTokenEndpoint() async throws {
        let token = Data(#"{"access_token":"\#(Self.jwt(sub: userID))","refresh_token":"r-1","expires_in":3600}"#.utf8)
        let profile = profile
        let log = Self.route { $0 == "/oauth2/token" ? (200, token) : (200, profile) }
        let auth = auth()
        try await auth.finishOAuth(callback: URL(string: "bindle://auth-callback?code=abc")!, pkce: PKCE(verifier: "v-1"))
        XCTAssertEqual(log.calls.first, "/oauth2/token")
        XCTAssertEqual(auth.session?.userID, userID)
        XCTAssertEqual(auth.session?.refreshToken, "r-1")
    }

    func testRefreshKeepsTheRefreshToken() async throws {
        let userID = userID
        _ = Self.route { _ in (200, Self.authResult(sub: userID, refresh: false)) }
        let expired = AuthSession(accessToken: "old", refreshToken: "keep-me", expiresAt: .distantPast, userID: userID)
        let auth = auth(MemorySessionStore(expired))
        let token = try await auth.validAccessToken()
        XCTAssertEqual(token, Self.jwt(sub: userID))
        XCTAssertEqual(auth.session?.refreshToken, "keep-me")
    }

    func testRevokedRefreshSignsOut() async {
        _ = Self.route { _ in Self.error("NotAuthorizedException") }
        let store = MemorySessionStore(AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantPast, userID: userID))
        let auth = auth(store)
        do {
            _ = try await auth.validAccessToken()
            XCTFail("expected unauthorized")
        } catch {
            XCTAssertEqual(error as? SupabaseError, .unauthorized)
        }
        XCTAssertNil(store.load())
    }

    func testDeleteAccountAlsoDeletesTheCognitoUser() async throws {
        let log = Self.route { _ in (200, Data("{}".utf8)) }
        let auth = auth(MemorySessionStore(AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: userID)))
        try await auth.deleteAccount()
        XCTAssertEqual(log.calls, ["/rest/v1/rpc/delete_my_account", "DeleteUser"])
        XCTAssertNil(auth.session)
    }

    func testConfigurationPicksCognitoOnlyWhenComplete() {
        let base: [String: Any] = [
            "BindleAuth": "cognito", "BindleCognitoRegion": "us-east-1",
            "BindleCognitoClientID": "client-1", "BindleCognitoDomain": "mybinder-dev.auth.us-east-1.amazoncognito.com",
        ]
        XCTAssertEqual(AppConfiguration(infoDictionary: base).cognito, config)
        XCTAssertNil(AppConfiguration(infoDictionary: base.merging(["BindleCognitoClientID": " "]) { $1 }).cognito)
        XCTAssertNil(AppConfiguration(infoDictionary: base.merging(["BindleAuth": "supabase"]) { $1 }).cognito)
        XCTAssertTrue(AppConfiguration(infoDictionary: base).authBackend(http: nil) is CognitoAuthBackend)
    }
}

/// Operations a stubbed session saw, in order.
final class CallLog: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [String] = []
    var calls: [String] { lock.withLock { list } }
    func append(_ call: String) { lock.withLock { list.append(call) } }
}
