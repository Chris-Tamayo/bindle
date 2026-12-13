import SwiftData
import SwiftUI

/// Profile tab (owner, 2026-12-12): who you are, then your binders and pages.
/// Account, sync, plan, community and legal live in Settings behind the gear.
/// This is your own profile, not a public one: there are no follows.
struct ProfileView: View {
    @Environment(AuthService.self) private var auth
    @Environment(ProStore.self) private var pro
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]
    @Query private var pages: [Page]

    @State private var path = NavigationPath()
    @State private var segment: BindersSegment = .binders
    @State private var showUsername = false
    @State private var showSignIn = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var access: BinderAccess { BinderAccess(binders: binders, isPro: pro.isPro) }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScreenHeader("Profile") {
                    HeaderIconButton("Settings", systemImage: "gearshape") { path.append(ProfileRoute.settings) }
                        .accessibilityIdentifier("profile.settings")
                }
                accountHeader
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.sm)
                UnderlineTabs(options: BindersSegment.allCases, selection: $segment, title: \.title, identifier: "profile.segment")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.md)
                switch segment {
                case .binders:
                    if binders.isEmpty { bindersEmpty } else { binderList }
                case .pages:
                    AllPagesView { path.append($0) }
                case .owned:
                    OwnedCardsView()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(BindleColor.background)
            .rootScreen(title: "Profile")
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case .settings: SettingsView()
                }
            }
            .navigationDestination(for: Binder.self) { BinderDetailView(binder: $0) }
            .navigationDestination(for: Page.self) { PageBuilderView(page: $0) }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .sheet(isPresented: $showUsername) { UsernameView() }
            .sheet(isPresented: $showSignIn) { SignInSheet() }
            .task(id: auth.session?.userID) {
                guard auth.session != nil else { return }
                try? await auth.loadProfile()
            }
        }
    }

    /// A square monogram, your name, and what you've made. At accessibility
    /// text sizes the Sign in button drops under the name so nothing clips.
    private var accountHeader: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            HStack(spacing: BindleSpacing.sm) {
                monogram
                VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                    name
                    Text(countsText)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("profile.counts")
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                if auth.session == nil, !typeSize.isAccessibilitySize { signInButton }
            }
            if auth.session == nil, typeSize.isAccessibilitySize { signInButton }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var signInButton: some View {
        Button("Sign in") { showSignIn = true }
            .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
            .fixedSize()
            .accessibilityIdentifier("profile.signIn")
    }

    private var monogram: some View {
        Group {
            if auth.session != nil, let username = auth.profile?.username, let first = username.first {
                Text(String(first).uppercased())
                    .font(.inter(.title2, .medium))
            } else {
                Image(systemName: "person")
                    .font(BindleIcon.large)
            }
        }
        .foregroundStyle(BindleColor.background)
        .frame(width: 56, height: 56)
        .background(Rectangle().fill(BindleColor.ink))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var name: some View {
        if auth.session == nil {
            Text("Not signed in")
                .font(.inter(.title3, .semibold))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile.name")
        } else if let username = auth.profile?.username {
            Text("@\(username)")
                .font(.inter(.title3, .semibold))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile.name")
        } else {
            Button { showUsername = true } label: {
                HStack(spacing: BindleSpacing.xxs) {
                    Text("Choose a username")
                        .font(.inter(.title3, .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.right")
                        .font(BindleIcon.chevron)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(BindleColor.ink)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile.name")
        }
    }

    private var countsText: String {
        let binderText = "\(binders.count) binder\(binders.count == 1 ? "" : "s")"
        let pageText = "\(pages.count) page\(pages.count == 1 ? "" : "s")"
        return "\(binderText) · \(pageText)"
    }

    private var bindersEmpty: some View {
        EmptyStateView(
            title: "No binders yet",
            message: "Binders you make in the Binders tab show up here."
        )
    }

    private var binderList: some View {
        List {
            ForEach(binders) { binder in
                NavigationLink(value: binder) {
                    BinderRow(binder: binder, isReadOnly: access.isReadOnly(binder))
                }
                .bindleRow()
                .accessibilityIdentifier("profile.binder.\(binder.title)")
            }
        }
        .bindleList()
    }
}

/// Pushed screens from the Profile tab that aren't models.
enum ProfileRoute: Hashable {
    case settings
}

/// Sign in from the Profile header without leaving the tab. Closes itself
/// once a session arrives.
private struct SignInSheet: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                SignInOptionsView(
                    subtitle: "Back up your binders, use them on all your devices, and share pages on Discover. "
                        + "You don't need an account to build pages."
                )
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle("Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onChange(of: auth.session?.userID) { _, userID in
            if userID != nil { dismiss() }
        }
    }
}
