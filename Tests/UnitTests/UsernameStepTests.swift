import XCTest
@testable import Bindle

/// The username step at the end of signing in.
@MainActor
final class UsernameStepTests: XCTestCase {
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

    private nonisolated static func profile(_ username: String?) -> (Int, Data) {
        let name = username.map { "\"\($0)\"" } ?? "null"
        return (200, Data(#"{"id":"11111111-1111-1111-1111-111111111111","username":\#(name),"is_pro":false}"#.utf8))
    }

    /// Answers sign-in with a session, and the profile calls as given.
    private nonisolated static func route(
        profile: @escaping @Sendable () -> (Int, Data),
        claim: @escaping @Sendable () -> (Int, Data) = { (200, Data("\"ash\"".utf8)) }
    ) {
        let token = Data("""
        {"access_token":"a","refresh_token":"r","expires_in":3600,"token_type":"bearer",
         "user":{"id":"11111111-1111-1111-1111-111111111111"}}
        """.utf8)
        StubURLProtocol.handler = { request in
            let path = request.url!.path
            let (status, data) = path.hasSuffix("/token") ? (200, token) : path.hasSuffix("/claim_username") ? claim() : profile()
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, data)
        }
    }

    private func signedIn() async throws -> AuthService {
        let auth = AuthService(http: http, store: MemorySessionStore())
        XCTAssertTrue(auth.isSigningIn)
        try await auth.signInWithApple(idToken: "t", rawNonce: "n")
        XCTAssertNotNil(auth.session)
        XCTAssertFalse(auth.isFinishingSignIn)
        return auth
    }

    func testAccountWithoutAUsernameIsAskedForOne() async throws {
        Self.route(profile: { Self.profile(nil) })
        let auth = try await signedIn()
        XCTAssertTrue(auth.isChoosingUsername)
        XCTAssertTrue(auth.isSigningIn)
    }

    func testAccountWithAUsernameGoesStraightIn() async throws {
        Self.route(profile: { Self.profile("ash") })
        let auth = try await signedIn()
        XCTAssertFalse(auth.isChoosingUsername)
        XCTAssertFalse(auth.isSigningIn)
    }

    func testProfileThatDoesNotLoadIsNotAskedForAUsername() async throws {
        Self.route(profile: { (401, Data("{}".utf8)) })
        let auth = try await signedIn()
        XCTAssertFalse(auth.isChoosingUsername)
        XCTAssertFalse(auth.isSigningIn)
    }

    func testClaimingAUsernameEndsTheStep() async throws {
        let claimed = CallLog()
        Self.route(
            profile: { Self.profile(claimed.calls.isEmpty ? nil : "ash") },
            claim: { claimed.append("claim"); return (200, Data("\"ash\"".utf8)) }
        )
        let auth = try await signedIn()
        try await auth.claimUsername("ash")
        XCTAssertEqual(auth.profile?.username, "ash")
        XCTAssertFalse(auth.isSigningIn)
    }

    func testFailedSaveKeepsTheStepUntilSkipped() async throws {
        Self.route(profile: { Self.profile(nil) }, claim: { (503, Data()) })
        let auth = try await signedIn()
        do {
            try await auth.claimUsername("ash")
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(UsernameStepView.allowsSkip(after: error))
        }
        XCTAssertTrue(auth.isSigningIn)
        auth.skipUsername()
        XCTAssertFalse(auth.isSigningIn)
        XCTAssertTrue(auth.needsUsername, "Publishing still asks")
    }

    func testOnlyARejectedNameHoldsThemOnTheStep() {
        XCTAssertFalse(UsernameStepView.allowsSkip(after: SupabaseError.message("That username is taken.")))
        XCTAssertTrue(UsernameStepView.allowsSkip(after: SupabaseError.offline))
        XCTAssertTrue(UsernameStepView.allowsSkip(after: SupabaseError.unauthorized))
    }

    func testRelaunchDoesNotAskAgain() async throws {
        Self.route(profile: { Self.profile(nil) })
        let session = AuthSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: UUID())
        let auth = AuthService(http: http, store: MemorySessionStore(session))
        try await auth.loadProfile()
        XCTAssertFalse(auth.isSigningIn)
    }

    func testSigningOutEndsTheStep() async throws {
        Self.route(profile: { Self.profile(nil) })
        let auth = try await signedIn()
        await auth.signOut()
        XCTAssertFalse(auth.isChoosingUsername)
        XCTAssertNil(auth.session)
    }
}
