import SwiftUI

/// Phase 0 placeholder. Accounts arrive in Phase 3. Shows the build
/// environment so testers can tell which backend they are on.
struct ProfileView: View {
    @Environment(\.appConfiguration) private var configuration

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Environment", value: configuration.environment.rawValue)
                    LabeledContent("Backend", value: configuration.isBackendConfigured ? "Configured" : "Not configured")
                }
                Section {
                    Text(Self.disclaimer)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BindleColor.background)
            .navigationTitle("Profile")
        }
    }

    /// Required unofficial-app notice (PRD: Intellectual property).
    static let disclaimer = """
        Bindle is an unofficial fan app. It is not affiliated with, endorsed by, or sponsored by \
        Nintendo, Creatures Inc., GAME FREAK inc., or The Pokémon Company.
        """
}

#Preview {
    ProfileView()
}
