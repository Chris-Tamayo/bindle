import SwiftData
import SwiftUI

@main
struct BindleApp: App {
    private let configuration = AppConfiguration.current
    /// UI tests launch with `-ui-testing` to get a fresh in-memory store.
    private let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")

    init() {
        // Card thumbnails are cached on disk so grids stay fast and work offline (PRD Q30).
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.appConfiguration, configuration)
                .environment(\.cardCatalog, configuration.makeCardCatalog(isUITesting: isUITesting))
                .tint(BindleColor.accent)
        }
        .modelContainer(for: [Binder.self, Page.self], inMemory: isUITesting)
    }
}

private struct AppConfigurationKey: EnvironmentKey {
    static let defaultValue = AppConfiguration(environment: .development, supabaseURL: nil, supabaseAnonKey: nil)
}

extension EnvironmentValues {
    var appConfiguration: AppConfiguration {
        get { self[AppConfigurationKey.self] }
        set { self[AppConfigurationKey.self] = newValue }
    }
}
