import SwiftData
import SwiftUI

@main
struct BindleApp: App {
    private let configuration = AppConfiguration.current
    /// UI tests launch with `-ui-testing` to get a fresh in-memory store.
    private let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
    /// Made once, so its cache of recent searches lasts the whole session.
    private let cardCatalog: any CardCatalog
    @State private var auth: AuthService
    @State private var sync = SyncEngine()
    @State private var prices: PriceStore
    @State private var pro: ProStore
    @State private var analytics: Analytics
    @State private var crashReporter: CrashReporter?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        InterFace.applyToBars()
        // Card thumbnails are cached on disk so grids stay fast and work offline (PRD Q30).
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
        let uiTesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        // UI tests start from the same blank slate as the in-memory store,
        // whatever language a person last picked on this simulator.
        if uiTesting {
            // XCUITest waits for every transition to finish before each step.
            UIView.setAnimationsEnabled(false)
            CollectingPreferences.reset()
            InterestLog.standard.reset()
            UserDefaults.standard.removeObject(forKey: CelebrationMemory.key)
            UserDefaults.standard.removeObject(forKey: CardSearchLayout.storageKey)
        }
        cardCatalog = AppConfiguration.current.makeCardCatalog(isUITesting: uiTesting)
        let http = uiTesting ? nil : AppConfiguration.current.supabaseHTTP
        // `-signed-in`: a local stand-in session, so UI tests can reach Save and
        // Binders › Saved against the offline services. It never reaches a server.
        let uiSession = ProcessInfo.processInfo.arguments.contains("-signed-in")
            ? AuthSession(accessToken: "ui-testing", refreshToken: "ui-testing", expiresAt: .distantFuture,
                          userID: UUID(uuidString: "00000000-0000-0000-0000-0000000000a1")!)
            : nil
        let grants = uiTesting ? Self.uiTestingGrants(for: uiSession) : ProGrantStore()
        let authService = AuthService(
            http: http,
            backend: AppConfiguration.current.authBackend(http: http),
            store: uiTesting ? MemorySessionStore(uiSession) : AppConfiguration.current.sessionStore,
            grants: grants
        )
        _auth = State(initialValue: authService)
        let tracker: Analytics = if let http {
            Analytics(uploader: SupabaseAnalyticsUploader(http: http) { @MainActor in
                authService.session == nil ? nil : try? await authService.validAccessToken()
            })
        } else {
            Analytics.disabled
        }
        _analytics = State(initialValue: tracker)
        _crashReporter = State(initialValue: http == nil ? nil : CrashReporter(analytics: tracker))
        let arguments = ProcessInfo.processInfo.arguments
        let priceService: any PriceService = if let http {
            SupabasePriceService(http: http)
        } else if uiTesting && arguments.contains("-slow-prices") {
            SlowPriceService()
        } else if uiTesting && arguments.contains("-fixture-prices") {
            FixturePriceService()
        } else {
            NoPriceService()
        }
        _prices = State(initialValue: PriceStore(service: priceService))
        let purchases: any PurchaseBackend = uiTesting
            ? FakePurchaseBackend(subscribed: arguments.contains("-pro"))
            : StoreKitBackend()
        _pro = State(initialValue: ProStore(backend: purchases))
    }

    var body: some Scene {
        WindowGroup {
            // Environment values flow down, so the sync modifier sits inside them.
            RootView()
                // Inter for any text without its own font (list rows, alerts' fields, menus).
                .font(.inter(.body))
                .syncsWhileSignedIn()
                .environment(\.appConfiguration, configuration)
                .environment(\.cardCatalog, cardCatalog)
                .environment(\.discovery, makeDiscovery())
                .environment(\.social, makeSocial())
                .environment(\.moderation, makeModeration())
                .environment(\.sharing, makeSharing())
                .environment(auth)
                .environment(sync)
                .environment(prices)
                .environment(pro)
                .environment(\.analytics, analytics)
                .task {
                    analytics.track(.appOpened)
                    await analytics.flush()
                    await pro.start()
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .background { Task { await analytics.flush() } }
                    // At launch and on every return, so free Pro starts and ends without opening Settings.
                    if phase == .active, auth.session != nil { Task { try? await auth.loadProfile() } }
                }
                .onChange(of: auth.proGrant, initial: true) { _, grant in pro.grant = grant }
                .tint(BindleColor.accent)
                // The app follows the phone's light/dark setting. UI tests pass
                // `-dark` to audit dark mode, since the simulator can't be switched from a test.
                .preferredColorScheme(isUITesting && ProcessInfo.processInfo.arguments.contains("-dark") ? .dark : nil)
        }
        .modelContainer(
            for: [Binder.self, Page.self, SyncTombstone.self, WishlistItem.self, OwnedCard.self, OwnedCopies.self,
                  BinderFolder.self],
            inMemory: isUITesting
        )
    }
}

extension BindleApp {
    /// With `-signed-in`, `-pro-until 2027-12-23` or `-pro-until forever` starts UI tests with free Pro.
    private static func uiTestingGrants(for session: AuthSession?) -> ProGrantStore? {
        // Launch arguments of the form `-name value` land in UserDefaults.
        guard let session, let until = UserDefaults.standard.string(forKey: "pro-until"),
              let defaults = UserDefaults(suiteName: "ui-testing.pro-grant") else { return nil }
        let store = ProGrantStore(defaults: defaults)
        let date = try? Date(until, strategy: .iso8601.year().month().day())
        store.save(until == "forever" || date != nil ? ProGrant(userID: session.userID, until: date) : nil)
        return store
    }

    /// Backend discovery when configured, sample seed pages otherwise.
    private func makeDiscovery() -> any DiscoveryService {
        guard !isUITesting, let http = configuration.supabaseHTTP else {
            // `-empty-feed`: no pages, to see Discover's empty state in UI tests.
            let emptyFeed = ProcessInfo.processInfo.arguments.contains("-empty-feed")
            return emptyFeed ? FixtureDiscoveryService(pages: []) : FixtureDiscoveryService()
        }
        return SupabaseDiscoveryService(http: http) { [auth] in
            let signedIn = await auth.session != nil
            return signedIn ? try? await auth.validAccessToken() : nil
        }
    }
}

extension BindleApp {
    /// Likes and saves go to the backend when configured; offline stand-in otherwise.
    private func makeSocial() -> any SocialService {
        guard !isUITesting, let http = configuration.supabaseHTTP else { return FixtureSocialService() }
        return SupabaseSocialService(http: http) { [auth] in try await auth.validAccessToken() }
    }
}

extension BindleApp {
    /// Report, block and moderation go to the backend when configured.
    private func makeModeration() -> any ModerationService {
        guard !isUITesting, let http = configuration.supabaseHTTP else { return UnavailableModerationService() }
        return SupabaseModerationService(http: http) { [auth] in try await auth.validAccessToken() }
    }
}

extension BindleApp {
    /// Share links go to the backend when configured; sample links otherwise.
    private func makeSharing() -> any ShareService {
        guard !isUITesting, let http = configuration.supabaseHTTP else { return FixtureShareService() }
        return SupabaseShareService(http: http) { [auth] in
            let signedIn = await auth.session != nil
            return signedIn ? try? await auth.validAccessToken() : nil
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
