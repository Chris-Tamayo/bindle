import Foundation

/// The product name in one place (owner decision 2026-12-09, PRD v1.4 O).
/// The home-screen name comes from `APP_DISPLAY_NAME` in Config/Base.xcconfig.
enum AppBrand {
    static let name = "MyBinder"
    static let pro = "\(name) Pro"
    /// The account behind MyBinder picks. The server reserves the name.
    static let officialUsername = "mybinder"
    /// The one-line value proposition from onboarding (PRD v1.4 L).
    static let valueProposition = "Plan binder pages. Discover pages by card. Fill in what you own."
}
