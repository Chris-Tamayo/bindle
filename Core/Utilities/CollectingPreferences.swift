import Foundation

/// What onboarding's optional second screen asks (PRD v1.4 L): language
/// focus and collecting interests. A filter preference, never a lock-in.
enum LanguageFocus: String, CaseIterable, Identifiable, Sendable {
    case english, japanese, both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .english: "English"
        case .japanese: "Japanese"
        case .both: "Both"
        }
    }

    /// The card search's starting language filter.
    var searchLanguage: CardLanguage? {
        switch self {
        case .english: .en
        case .japanese: .ja
        case .both: nil
        }
    }
}

enum CollectingPreferences {
    static let languageKey = "prefs.languageFocus"
    static let interestsKey = "prefs.interests"
    static let onboardedKey = "onboarding.done"

    /// Starter interests; all optional. Used later to seed the feed.
    static let interestChoices = [
        "Eeveelutions", "Starters", "Legendaries", "Vintage", "Master sets", "Art rares", "Japanese exclusives", "Trainers",
    ]

    static func languageFocus(_ defaults: UserDefaults = .standard) -> LanguageFocus {
        defaults.string(forKey: languageKey).flatMap(LanguageFocus.init(rawValue:)) ?? .english
    }

    static func interests(_ defaults: UserDefaults = .standard) -> [String] {
        (defaults.string(forKey: interestsKey) ?? "").split(separator: "|").map(String.init)
    }

    /// Forgets the onboarding answers (language focus and interests).
    static func reset(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: languageKey)
        defaults.removeObject(forKey: interestsKey)
    }

    static func encode(_ interests: Set<String>) -> String {
        interestChoices.filter(interests.contains).joined(separator: "|")
    }
}
