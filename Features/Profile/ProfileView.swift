import SwiftData
import SwiftUI

/// Profile tab: account, sync, and legal. Signing in is optional; it unlocks
/// sync now and publishing, likes and saves in later phases.
struct ProfileView: View {
    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.appConfiguration) private var configuration
    @Environment(\.modelContext) private var context
    @Environment(\.analytics) private var analytics
    @Query private var binders: [Binder]

    @State private var showUsername = false
    @State private var confirmDelete = false
    @State private var confirmSignOut = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScreenHeader("Profile")
                List {
                    if let session = auth.session {
                        signedIn(session)
                    } else {
                        signedOut
                    }
                    ProSection()
                    Section {
                        if auth.session != nil {
                            NavigationLink("Notifications") { NotificationsView() }
                                .accessibilityIdentifier("profile.notifications")
                        }
                        NavigationLink("This month's top creators") { LeaderboardView() }
                            .accessibilityIdentifier("profile.leaderboard")
                        if auth.session != nil {
                            NavigationLink("Blocked collectors") { BlockedUsersView() }
                                .accessibilityIdentifier("profile.blocked")
                        }
                        if auth.profile?.isAdmin == true {
                            NavigationLink("Moderation queue") { ModerationQueueView() }
                        }
                    } header: {
                        ListSectionLabel("Community")
                    }
                    .bindleRow()
                    LegalSection()
                    UsageDataSection()
                    Section {
                        LabeledContent("Environment", value: configuration.environment.rawValue)
                    } header: {
                        ListSectionLabel("App")
                    }
                    .bindleRow()
                    Text(Self.disclaimer)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .bindleRow(vertical: BindleSpacing.md)
                        .listRowSeparator(.hidden)
                }
                .font(BindleFont.body)
                .bindleList()
            }
            .background(BindleColor.background)
            .rootScreen(title: "Profile")
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .sheet(isPresented: $showUsername) { UsernameView() }
            .task(id: auth.session?.userID) {
                guard auth.session != nil else { return }
                try? await auth.loadProfile()
            }
            .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete account", role: .destructive) { deleteAccount() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your account, username and everything synced to it are deleted from our servers. Binders on this iPhone stay here.")
            }
            .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out") { Task { await auth.signOut() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your binders stay on this iPhone.")
            }
        }
    }

    /// One header per screen: the sign-in block sits under a small "Account"
    /// label like every other Profile section, not under a second big title.
    private var signedOut: some View {
        // The label sits in the row, not as a section header, so it doesn't
        // pin to the top on its own once the sign-in block scrolls away.
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            EyebrowLabel("Account")
            SignInOptionsView(
                subtitle: "Sign in to back up your binders and use them on all your devices. You don't need an account to build pages."
            )
        }
        .padding(.vertical, BindleSpacing.xs)
        .bindleRow()
        .listRowSeparator(.hidden)
    }

    /// Who you are: a square monogram, your username, and a way to change it.
    private var accountHeader: some View {
        Button {
            showUsername = true
        } label: {
            HStack(spacing: BindleSpacing.sm) {
                Text(String((auth.profile?.username ?? "?").prefix(1)).uppercased())
                    .font(.inter(.title2, .medium))
                    .foregroundStyle(BindleColor.background)
                    .frame(width: 56, height: 56)
                    .background(Rectangle().fill(BindleColor.ink))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(auth.profile?.username.map { "@\($0)" } ?? "Choose a username")
                        .font(.inter(.title3, .semibold))
                        .foregroundStyle(BindleColor.ink)
                    Text("Signed in")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(BindleIcon.chevron)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Change your username")
        .accessibilityIdentifier("profile.account")
    }

    @ViewBuilder
    private func signedIn(_ session: AuthSession) -> some View {
        accountHeader
            .bindleRow(vertical: BindleSpacing.sm)

        Section {
            switch sync.uploadConsent(for: session.userID) {
            case .some(true):
                LabeledContent("Sync", value: syncStatusText)
                Button("Sync now") { Task { await syncNow(session) } }
            case .some(false), .none:
                VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                    Text(binders.isEmpty
                         ? "Turn on sync to back up the binders you make."
                         : "Upload the \(binders.count) binder\(binders.count == 1 ? "" : "s") on this iPhone to your account?")
                        .font(BindleFont.body)
                    Text("Nothing in your account is overwritten. You can keep building offline either way.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Button(binders.isEmpty ? "Turn on sync" : "Upload and turn on sync") {
                    sync.setUploadConsent(true, for: session.userID)
                    Task { await syncNow(session) }
                }
                .accessibilityIdentifier("profile.enableSync")
            }
        } header: {
            ListSectionLabel("Sync")
        }
        .bindleRow()

        Section {
            Button("Sign out") { confirmSignOut = true }
            Button("Delete account", role: .destructive) { confirmDelete = true }
            if let errorText {
                Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
            }
        } header: {
            ListSectionLabel("Account")
        }
        .bindleRow()
    }

    private var syncStatusText: String {
        switch sync.status {
        case .idle: "On"
        case .syncing: "Syncing…"
        case .synced(let date): "Synced \(date.formatted(.relative(presentation: .named)))"
        case .failed(let message): message
        }
    }

    private func syncNow(_ session: AuthSession) async {
        guard let http = configuration.supabaseHTTP else { return }
        let remote = SupabaseSyncRemote(http: http) { [auth] in try await auth.validAccessToken() }
        await sync.sync(user: session.userID, remote: remote, context: context)
    }

    private func deleteAccount() {
        Task {
            do {
                try await auth.deleteAccount()
                await analytics.resetInstallID()
                errorText = nil
            } catch SupabaseError.offline {
                errorText = "You're offline. Connect and try again."
            } catch {
                errorText = "Couldn't delete your account right now. Try again, or contact support."
            }
        }
    }

    /// Required unofficial-app notice (PRD: Intellectual property).
    static let disclaimer = """
        \(AppBrand.name) is an unofficial fan app. It is not affiliated with, endorsed by, or sponsored by \
        Nintendo, Creatures Inc., GAME FREAK inc., or The Pokémon Company.
        """
}
