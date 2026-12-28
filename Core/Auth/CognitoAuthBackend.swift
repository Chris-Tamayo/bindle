import Foundation

/// Where this build's Cognito user pool is. All public: a pool's app client
/// id and sign-in domain ship in every app that uses it.
struct CognitoConfiguration: Equatable, Sendable {
    let region: String
    let clientID: String
    /// <prefix>.auth.<region>.amazoncognito.com, the managed sign-in for Apple and Google.
    let domain: String

    var apiURL: URL { URL(string: "https://cognito-idp.\(region).amazonaws.com/")! }
    var domainURL: URL { URL(string: "https://\(domain)")! }
}

/// Sessions from an Amazon Cognito user pool, without the AWS SDK:
/// - Apple and Google: the pool's managed sign-in with PKCE, then /oauth2/token.
/// - Email codes: choice-based sign-in (USER_AUTH, EMAIL_OTP). A new address
///   signs up without a password and confirms with the emailed code.
/// The pool's pre-token Lambda adds `role` and `email` for the API.
struct CognitoAuthBackend: AuthBackend {
    let config: CognitoConfiguration
    var session: URLSession = .shared

    var usesNativeApple: Bool { false }

    /// Cognito can't take Apple's native token; the Apple button uses `oauthURL`.
    func signInWithApple(idToken: String, rawNonce: String, now: Date) async throws -> AuthSession {
        throw SupabaseError.message("Sign in with Apple opens in a browser sheet in this build.")
    }

    func oauthURL(provider: String, pkce: PKCE) throws -> URL {
        var components = URLComponents(url: config.domainURL.appending(path: "oauth2/authorize"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "redirect_uri", value: AuthService.oauthRedirect),
            URLQueryItem(name: "identity_provider", value: provider == "apple" ? "SignInWithApple" : "Google"),
            URLQueryItem(name: "scope", value: "openid email profile aws.cognito.signin.user.admin"),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        guard let url = components?.url else { throw SupabaseError.invalidResponse }
        return url
    }

    func finishOAuth(code: String, pkce: PKCE, now: Date) async throws -> AuthSession {
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "redirect_uri", value: AuthService.oauthRedirect),
            URLQueryItem(name: "code_verifier", value: pkce.verifier),
        ]
        var request = URLRequest(url: config.domainURL.appending(path: "oauth2/token"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)
        let data = try await send(request)
        guard let tokens = try? JSONDecoder().decode(OAuthTokens.self, from: data) else { throw SupabaseError.invalidResponse }
        return try Self.session(access: tokens.access_token, refresh: tokens.refresh_token, expiresIn: tokens.expires_in, now: now)
    }

    func sendEmailCode(to email: String) async throws -> EmailCodeChallenge {
        do {
            _ = try await call("SignUp", ["ClientId": config.clientID, "Username": email,
                                          "UserAttributes": [["Name": "email", "Value": email]]])
            return .confirmSignUp
        } catch CognitoError.service("UsernameExistsException", _) {
            do {
                let reply = try await call("InitiateAuth", [
                    "AuthFlow": "USER_AUTH", "ClientId": config.clientID,
                    "AuthParameters": ["USERNAME": email, "PREFERRED_CHALLENGE": "EMAIL_OTP"],
                ])
                guard let session = reply["Session"] as? String else { throw SupabaseError.invalidResponse }
                return .signIn(session: session)
            } catch CognitoError.service("UserNotConfirmedException", _) {
                // Signed up before but never entered the code: send a new one.
                _ = try await call("ResendConfirmationCode", ["ClientId": config.clientID, "Username": email])
                return .confirmSignUp
            }
        }
    }

    func verifyEmailCode(_ code: String, email: String, challenge: EmailCodeChallenge, now: Date) async throws -> AuthSession {
        let reply: [String: Any]
        switch challenge {
        case .confirmSignUp:
            let confirmed = try await call("ConfirmSignUp", ["ClientId": config.clientID, "Username": email, "ConfirmationCode": code])
            guard let session = confirmed["Session"] as? String else { throw SupabaseError.invalidResponse }
            reply = try await call("InitiateAuth", [
                "AuthFlow": "USER_AUTH", "ClientId": config.clientID,
                "AuthParameters": ["USERNAME": email], "Session": session,
            ])
        case .signIn(let session):
            reply = try await call("RespondToAuthChallenge", [
                "ChallengeName": "EMAIL_OTP", "ClientId": config.clientID, "Session": session,
                "ChallengeResponses": ["USERNAME": email, "EMAIL_OTP_CODE": code],
            ])
        case .plain:
            throw SupabaseError.message("Send a new code and try again.")
        }
        return try Self.session(authenticationResult: reply, refreshToken: nil, now: now)
    }

    func refresh(_ session: AuthSession, now: Date) async throws -> AuthSession {
        do {
            let reply = try await call("InitiateAuth", [
                "AuthFlow": "REFRESH_TOKEN_AUTH", "ClientId": config.clientID,
                "AuthParameters": ["REFRESH_TOKEN": session.refreshToken],
            ])
            return try Self.session(authenticationResult: reply, refreshToken: session.refreshToken, now: now)
        } catch CognitoError.service("NotAuthorizedException", _) {
            throw SupabaseError.unauthorized
        }
    }

    func signOut(_ session: AuthSession) async {
        _ = try? await call("RevokeToken", ["ClientId": config.clientID, "Token": session.refreshToken])
    }

    func deleteUser(_ session: AuthSession) async throws {
        _ = try await call("DeleteUser", ["AccessToken": session.accessToken])
    }

    // MARK: Tokens

    private struct OAuthTokens: Decodable {
        // swiftlint:disable identifier_name
        let access_token: String
        let refresh_token: String
        let expires_in: Double
        // swiftlint:enable identifier_name
    }

    /// From an InitiateAuth or RespondToAuthChallenge reply. A refresh keeps
    /// the old refresh token unless Cognito sent a new one.
    static func session(authenticationResult reply: [String: Any], refreshToken: String?, now: Date) throws -> AuthSession {
        guard
            let result = reply["AuthenticationResult"] as? [String: Any],
            let access = result["AccessToken"] as? String,
            let refresh = result["RefreshToken"] as? String ?? refreshToken,
            let expiresIn = result["ExpiresIn"] as? Double
        else { throw SupabaseError.invalidResponse }
        return try session(access: access, refresh: refresh, expiresIn: expiresIn, now: now)
    }

    /// The user id is the access token's `sub`, the same id the database uses.
    static func session(access: String, refresh: String, expiresIn: Double, now: Date) throws -> AuthSession {
        guard let sub = JWT.claims(access)?["sub"] as? String, let userID = UUID(uuidString: sub) else {
            throw SupabaseError.invalidResponse
        }
        return AuthSession(accessToken: access, refreshToken: refresh, expiresAt: now.addingTimeInterval(expiresIn), userID: userID)
    }

    // MARK: HTTP

    /// One Cognito user pools API call (JSON 1.1, unsigned: public client).
    private func call(_ operation: String, _ body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: config.apiURL)
        request.httpMethod = "POST"
        request.setValue("application/x-amz-json-1.1", forHTTPHeaderField: "Content-Type")
        request.setValue("AWSCognitoIdentityProviderService.\(operation)", forHTTPHeaderField: "X-Amz-Target")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(request)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 20
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where SupabaseHTTP.offlineCodes.contains(error.code) {
            throw SupabaseError.offline
        } catch let error as URLError where SupabaseHTTP.unreachableCodes.contains(error.code) {
            throw SupabaseError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw SupabaseError.invalidResponse }
        if (200..<300).contains(http.statusCode) { return data }
        throw CognitoError.from(data, status: http.statusCode)
    }
}

/// A Cognito error reply: {"__type": "CodeMismatchException", "message": "..."},
/// or {"error": "invalid_grant"} from /oauth2/token.
enum CognitoError: Error, Equatable {
    case service(String, message: String)

    static func from(_ data: Data, status: Int) -> Error {
        let object = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard let type = (object["__type"] as? String)?.components(separatedBy: "#").last ?? object["error"] as? String else {
            return status == 401 || status == 403 ? SupabaseError.unauthorized : SupabaseError.server(status: status)
        }
        switch type {
        case "CodeMismatchException": return SupabaseError.message("That code isn't right. Check the email and try again.")
        case "ExpiredCodeException": return SupabaseError.message("That code expired. Send a new one.")
        case "TooManyRequestsException", "LimitExceededException", "TooManyFailedAttemptsException":
            return SupabaseError.message("Too many tries. Wait a few minutes and try again.")
        default: return CognitoError.service(type, message: object["message"] as? String ?? "")
        }
    }
}

/// Reads a JWT's claims. No signature check: the app only needs its own id.
enum JWT {
    static func claims(_ token: String) -> [String: Any]? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
