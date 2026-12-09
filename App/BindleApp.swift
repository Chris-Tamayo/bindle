import SwiftUI

@main
struct BindleApp: App {
    private let configuration = AppConfiguration.current

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.appConfiguration, configuration)
                .tint(BindleColor.accent)
        }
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
