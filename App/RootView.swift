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

struct RootView: View {
    @State private var selection: AppTab = .discover
    @State private var showsOnboarding = RootView.needsOnboarding
    @Environment(\.analytics) private var analytics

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
