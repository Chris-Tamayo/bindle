import SwiftUI

/// The five primary tabs (PRD: Information architecture).
enum AppTab: String, CaseIterable, Identifiable {
    case discover, search, binders, wishlist, profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .discover: "Discover"
        case .search: "Search"
        case .binders: "Collection"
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// First launch only. UI tests skip it unless launched with `-onboarding`.
    private static var needsOnboarding: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ui-testing") { return arguments.contains("-onboarding") }
        return !UserDefaults.standard.bool(forKey: WelcomeStep.doneKey)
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
        .accessibilityHidden(showsOnboarding)
        // An overlay, not a full-screen cover: a cover slides up after the
        // first frame, so Discover flashed before the welcome tour.
        .overlay {
            if showsOnboarding {
                OnboardingView { tab in
                    UserDefaults.standard.set(true, forKey: WelcomeStep.doneKey)
                    selection = tab
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { showsOnboarding = false }
                    analytics.track(.onboardingCompleted, ["start": tab.rawValue])
                }
                .transition(.opacity)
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
            // Cards marked owned on a page join the owned list (2026-12-23).
            OwnedLibrary(context: context).adoptMarks()
            BinderStore(context: context).persist()
            if let url = Self.uiTestURL { open(url) }
        }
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
