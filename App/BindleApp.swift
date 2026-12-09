import SwiftData
import SwiftUI

@main
struct BindleApp: App {
    private let configuration = AppConfiguration.current
    /// UI tests launch with `-ui-testing` to get a fresh in-memory store.
    private let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.appConfiguration, configuration)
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
