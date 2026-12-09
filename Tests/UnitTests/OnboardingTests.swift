import XCTest
@testable import Bindle

final class OnboardingTests: XCTestCase {
    func testLanguageFocusSetsStartingSearchFilter() {
        XCTAssertEqual(LanguageFocus.english.searchLanguage, .en)
        XCTAssertEqual(LanguageFocus.japanese.searchLanguage, .ja)
        XCTAssertNil(LanguageFocus.both.searchLanguage)
    }

    func testPreferencesDefaultToEnglishAndNoInterests() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OnboardingTests"))
        defaults.removePersistentDomain(forName: "OnboardingTests")
        XCTAssertEqual(CollectingPreferences.languageFocus(defaults), .english)
        XCTAssertEqual(CollectingPreferences.interests(defaults), [])
    }

    func testInterestsRoundTripInDisplayOrder() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OnboardingTests"))
        defaults.set(CollectingPreferences.encode(["Vintage", "Eeveelutions"]), forKey: CollectingPreferences.interestsKey)
        XCTAssertEqual(CollectingPreferences.interests(defaults), ["Eeveelutions", "Vintage"])
        defaults.removePersistentDomain(forName: "OnboardingTests")
    }

    func testResetForgetsAnswersButKeepsOnboardedFlag() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OnboardingTests"))
        defaults.set(LanguageFocus.japanese.rawValue, forKey: CollectingPreferences.languageKey)
        defaults.set("Vintage", forKey: CollectingPreferences.interestsKey)
        defaults.set(true, forKey: CollectingPreferences.onboardedKey)
        CollectingPreferences.reset(defaults)
        XCTAssertEqual(CollectingPreferences.languageFocus(defaults), .english)
        XCTAssertEqual(CollectingPreferences.interests(defaults), [])
        XCTAssertTrue(defaults.bool(forKey: CollectingPreferences.onboardedKey))
        defaults.removePersistentDomain(forName: "OnboardingTests")
    }

    func testBrandName() {
        XCTAssertEqual(AppBrand.pro, "MyBinder Pro")
    }
}
