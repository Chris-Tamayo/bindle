import Foundation

/// Per-environment configuration read from Info.plist, which is filled from
/// Config/*.xcconfig at build time. Holds no secrets: only the Supabase URL
/// and its public anon key.
struct AppConfiguration: Equatable, Sendable {
    enum Environment: String, Sendable {
        case development, staging, production
    }

    let environment: Environment
    let supabaseURL: URL?
    let supabaseAnonKey: String?
    /// Sign-in through this Cognito pool instead of Supabase Auth (AWS move).
    var cognito: CognitoConfiguration?

    /// True once a Supabase project has been configured for this build.
    var isBackendConfigured: Bool {
        supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty
    }

    init(environment: Environment, supabaseURL: URL?, supabaseAnonKey: String?, cognito: CognitoConfiguration? = nil) {
        self.environment = environment
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.cognito = cognito
    }

    /// Reads configuration from an Info.plist dictionary. Unknown or missing
    /// values fall back to safe defaults instead of crashing.
    init(infoDictionary: [String: Any]) {
        let env = (infoDictionary["BindleEnvironment"] as? String).flatMap(Environment.init(rawValue:))
        environment = env ?? .development

        let urlString = (infoDictionary["BindleSupabaseURL"] as? String)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        supabaseURL = urlString.isEmpty ? nil : URL(string: urlString)

        let key = (infoDictionary["BindleSupabaseAnonKey"] as? String)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        supabaseAnonKey = key.isEmpty ? nil : key

        // BINDLE_AUTH = cognito, with the pool's region, app client and domain.
        let value = { (key: String) in (infoDictionary[key] as? String)?.trimmingCharacters(in: .whitespaces) ?? "" }
        let (region, clientID, domain) = (value("BindleCognitoRegion"), value("BindleCognitoClientID"), value("BindleCognitoDomain"))
        cognito = value("BindleAuth") == "cognito" && !region.isEmpty && !clientID.isEmpty && !domain.isEmpty
            ? CognitoConfiguration(region: region, clientID: clientID, domain: domain)
            : nil
    }

    static let current = AppConfiguration(infoDictionary: Bundle.main.infoDictionary ?? [:])
}

extension AppConfiguration {
    /// REST client for this build's Supabase project, or nil without one.
    var supabaseHTTP: SupabaseHTTP? {
        guard isBackendConfigured, let supabaseURL, let supabaseAnonKey else { return nil }
        return SupabaseHTTP(baseURL: supabaseURL, anonKey: supabaseAnonKey)
    }

    /// Who signs people in: Cognito when configured, else Supabase Auth.
    func authBackend(http: SupabaseHTTP?) -> (any AuthBackend)? {
        if let cognito { return CognitoAuthBackend(config: cognito) }
        return http.map(SupabaseAuthBackend.init(http:))
    }

    /// Separate keychain items, so switching backends never reuses the other's session.
    var sessionStore: KeychainSessionStore {
        cognito == nil ? KeychainSessionStore() : KeychainSessionStore(service: "app.bindle.auth.cognito")
    }
}
