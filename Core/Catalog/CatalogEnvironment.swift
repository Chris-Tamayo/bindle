import SwiftUI

extension AppConfiguration {
    /// The backend catalog when this build has a Supabase project, otherwise
    /// the bundled fixtures. UI tests always use fixtures.
    func makeCardCatalog(isUITesting: Bool) -> any CardCatalog {
        guard !isUITesting, let url = supabaseURL, let key = supabaseAnonKey, isBackendConfigured else {
            return FixtureCardCatalog.shared
        }
        return SupabaseCardCatalog(baseURL: url, anonKey: key)
    }
}

private struct CardCatalogKey: EnvironmentKey {
    static let defaultValue: any CardCatalog = FixtureCardCatalog.shared
}

extension EnvironmentValues {
    var cardCatalog: any CardCatalog {
        get { self[CardCatalogKey.self] }
        set { self[CardCatalogKey.self] = newValue }
    }
}
