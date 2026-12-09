import SwiftData
import SwiftUI

/// Keeps local binders in sync while signed in: on sign-in, when the app
/// becomes active, and when it goes to the background.
struct SyncCoordinator: ViewModifier {
    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.appConfiguration) private var configuration
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task(id: auth.session?.userID) { await run() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active || phase == .background {
                    Task { await run() }
                }
            }
    }

    private func run() async {
        guard let user = auth.session?.userID, let http = configuration.supabaseHTTP else { return }
        let remote = SupabaseSyncRemote(http: http) { [auth] in try await auth.validAccessToken() }
        await sync.sync(user: user, remote: remote, context: context)
    }
}

extension View {
    func syncsWhileSignedIn() -> some View { modifier(SyncCoordinator()) }
}
