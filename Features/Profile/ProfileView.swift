import SwiftData
import SwiftUI

/// Profile tabs (owner, 2026-12-15): what others see of you, then what you
/// saved. Binders and Pages show only what's public; the Binders tab keeps
/// everything. A binder is public once one of its pages is.
enum ProfileSegment: String, CaseIterable, Identifiable {
    case binders, pages, saved

    var id: String { rawValue }
    var title: String {
        switch self {
        case .binders: "Binders"
        case .pages: "Pages"
        case .saved: "Saved"
        }
    }
}

/// Profile tab: who you are, your public binders and pages, and Saved.
/// Account, sync, plan, community and legal live in Settings behind the gear.
/// There are no follows.
struct ProfileView: View {
    @Environment(AuthService.self) private var auth
    @Environment(ProStore.self) private var pro
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]
    @Query private var pages: [Page]

    @State private var path = NavigationPath()
    @State private var segment: ProfileSegment = .binders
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
                UnderlineTabs(options: ProfileSegment.allCases, selection: $segment, title: \.title, identifier: "profile.segment")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.md)
                switch segment {
                case .binders:
                    if publicBinders.isEmpty { bindersEmpty } else { binderList }
                case .pages:
                    if publicPages.isEmpty { pagesEmpty } else { pageGrid }
                case .saved:
                    SavedItemsView { showSignIn = true }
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
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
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
        } else if !auth.needsUsername {
            // The profile hasn't loaded, so there may well be a username.
            Text("Signed in")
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

    /// Binders with at least one published page.
    private var publicBinders: [Binder] { binders.filter { $0.pages.contains(where: \.isPublic) } }

    /// Published pages in binders, newest first.
    private var publicPages: [Page] {
        pages.filter { $0.isPublic && $0.binder != nil }.sorted { $0.updatedAt > $1.updatedAt }
    }

    private var countsText: String {
        let binderCount = publicBinders.count
        let pageCount = publicPages.count
        let binderText = "\(binderCount) public binder\(binderCount == 1 ? "" : "s")"
        let pageText = "\(pageCount) public page\(pageCount == 1 ? "" : "s")"
        return "\(binderText) · \(pageText)"
    }

    private var bindersEmpty: some View {
        EmptyStateView(
            title: "No public binders yet",
            message: "A binder shows here once you publish one of its pages. Everything else stays in the Binders tab."
        )
    }

    private var pagesEmpty: some View {
        EmptyStateView(
            title: "No public pages yet",
            message: "Pages you publish show here. Open a page and tap Publish to share it on Discover."
        )
    }

    private var pageGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top), GridItem(.flexible(), alignment: .top)],
                spacing: BindleSpacing.md
            ) {
                ForEach(publicPages) { page in
                    Button { path.append(page) } label: { ProfilePageCell(page: page) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profile.page.\(page.title)")
                }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.md)
        }
    }

    private var binderList: some View {
        List {
            ForEach(publicBinders) { binder in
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

/// One of your published pages: preview, title, binder.
private struct ProfilePageCell: View {
    let page: Page

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            PagePreview(grid: page.grid, background: page.binder?.pageBackground ?? .standard)
            Text(page.title)
                .font(BindleFont.body(.semibold))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let binder = page.binder {
                Text(binder.title)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Profile › Saved: pages and binders you saved from other collectors.
/// Saving needs an account, so signed out it offers sign-in.
struct SavedItemsView: View {
    let signIn: () -> Void

    @Environment(AuthService.self) private var auth
    @Environment(\.social) private var social
    @State private var items: SavedItems?
    @State private var failed = false

    var body: some View {
        Group {
            if auth.session == nil {
                EmptyStateView(
                    title: "Save pages and binders",
                    message: "Sign in, then tap Save on any page or binder in Discover to keep it here.",
                    actionTitle: "Sign in",
                    actionKind: .selected
                ) { signIn() }
            } else if let items, !items.isEmpty {
                list(items)
            } else if items != nil {
                EmptyStateView(
                    title: "Nothing saved yet",
                    message: "Tap Save on a page or binder in Discover to keep it here."
                )
            } else if failed {
                EmptyStateView(
                    title: "Couldn't load Saved",
                    message: "Check your connection and try again.",
                    actionTitle: "Try again",
                    actionKind: .selected
                ) { Task { await load() } }
            } else {
                SkeletonPageGrid().padding(BindleSpacing.pageMargin)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // Reloads each time it shows (also back from a page you unsaved).
        .onAppear { Task { await load() } }
        .onChange(of: auth.session?.userID) { Task { await load() } }
        .accessibilityIdentifier("profile.saved")
    }

    private static let columns = [
        GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top), GridItem(.flexible(), alignment: .top),
    ]

    private func list(_ items: SavedItems) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                if !items.binders.isEmpty {
                    SectionTitle(title: "Binders", detail: "\(items.binders.count)")
                    ForEach(items.binders) { binder in
                        NavigationLink(value: PublicBinderRoute(id: binder.id)) { PublicBinderRow(binder: binder) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("saved.binder.\(binder.title)")
                    }
                }
                if !items.pages.isEmpty {
                    SectionTitle(title: "Pages", detail: "\(items.pages.count)")
                    LazyVGrid(columns: Self.columns, spacing: BindleSpacing.md) {
                        ForEach(items.pages) { page in
                            NavigationLink(value: page) { PublicPageCell(page: page) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("saved.page.\(page.title)")
                        }
                    }
                }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.md)
        }
        .refreshable { await load() }
    }

    private func load() async {
        guard auth.session != nil else { return }
        do {
            items = try await social.savedItems()
            failed = false
        } catch {
            if items == nil { failed = true }
        }
    }
}

/// Pushed screens from the Profile tab that aren't models.
enum ProfileRoute: Hashable {
    case settings
}

/// Sign in from the Profile header without leaving the tab. Closes itself
/// once they're in and have a username.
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
            .navigationTitle(auth.isChoosingUsername ? "" : "Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !auth.isChoosingUsername {
                    ToolbarItem(placement: .cancellationAction) {
                        HeaderTextButton(title: "Cancel") { dismiss() }
                    }
                    .plainToolbarItem()
                }
            }
        }
        .closesAfterSignIn()
    }
}
