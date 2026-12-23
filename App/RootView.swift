import SwiftUI

/// The five primary tabs (PRD: Information architecture).
enum AppTab: String, CaseIterable, Identifiable {
    case discover, search, binders, wishlist, profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .discover: "Discover"
        case .search: "Search"
        case .binders: "Binders"
        case .wishlist: "Wishlist"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .discover: "rectangle.stack"
        case .search: "magnifyingglass"
        case .binders: "square.grid.3x3"
        case .wishlist: "checklist"
        case .profile: "person.crop.circle"
        }
    }
}

/// Switches the main tab from deep inside a screen, e.g. the blank page's
/// "Copy a page" opening Discover. Only ever called on the main actor.
struct OpenTabAction: @unchecked Sendable {
    var run: @MainActor (AppTab) -> Void = { _ in }
    @MainActor func callAsFunction(_ tab: AppTab) { run(tab) }
}

private struct OpenTabKey: EnvironmentKey {
    static let defaultValue = OpenTabAction()
}

extension EnvironmentValues {
    var openTab: OpenTabAction {
        get { self[OpenTabKey.self] }
        set { self[OpenTabKey.self] = newValue }
    }
}

/// A share link's token, as a sheet item.
struct SharedLinkToken: Identifiable, Equatable {
    let token: String
    var id: String { token }
}

struct RootView: View {
    @State private var selection: AppTab = .discover
    @State private var showsOnboarding = RootView.needsOnboarding
    /// A share link the app was opened with (universal link or mybinder://).
    @State private var sharedLink: SharedLinkToken?
    @Environment(\.analytics) private var analytics
    @Environment(\.modelContext) private var context

    /// First launch only. UI tests skip it unless launched with `-onboarding`.
    private static var needsOnboarding: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ui-testing") { return arguments.contains("-onboarding") }
        return !UserDefaults.standard.bool(forKey: CollectingPreferences.onboardedKey)
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppTab.allCases) { tab in
                screen(for: tab)
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
                    .accessibilityIdentifier("tab.\(tab.rawValue)")
            }
        }
        .fullScreenCover(isPresented: $showsOnboarding) {
            OnboardingView { tab in
                UserDefaults.standard.set(true, forKey: CollectingPreferences.onboardedKey)
                selection = tab
                showsOnboarding = false
                analytics.track(.onboardingCompleted, ["start": tab.rawValue])
            }
        }
        .celebratesCompletions()
        .sheet(item: $sharedLink) { SharedItemView(token: $0.token) }
        .onOpenURL(perform: open)
        .task {
            // Card banks moved from each page to its binder (2026-12-15).
            BinderStore(context: context).moveBanksToBinders()
            BinderStore(context: context).markSetPages()
            BinderStore(context: context).capitalizeSetTitles()
            if let url = Self.uiTestURL { open(url) }
        }
        .environment(\.openTab, OpenTabAction { selection = $0 })
        .providesPublicPageLook()
    }

    /// A share link from a universal link, mybinder://, or `-open-url` in UI tests.
    private func open(_ url: URL) {
        if let token = ShareURL.token(in: url) { sharedLink = SharedLinkToken(token: token) }
    }

    /// UI tests pass `-open-url <link>`: CI's simulator doesn't deliver
    /// XCUIApplication.open(_:) URLs to the app, so they go through here.
    private static var uiTestURL: URL? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-ui-testing"), let index = arguments.firstIndex(of: "-open-url"),
              index + 1 < arguments.count else { return nil }
        return URL(string: arguments[index + 1])
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .discover: DiscoverView()
        case .search: SearchView()
        case .binders: BindersView()
        case .wishlist: WishlistView()
        case .profile: ProfileView()
        }
    }
}

#Preview {
    RootView()
}
