import XCTest
@testable import Bindle

final class AppConfigurationTests: XCTestCase {
    func testReadsConfiguredValues() {
        let config = AppConfiguration(infoDictionary: [
            "BindleEnvironment": "staging",
            "BindleSupabaseURL": "https://example.supabase.co",
            "BindleSupabaseAnonKey": "anon-key",
        ])
        XCTAssertEqual(config.environment, .staging)
        XCTAssertEqual(config.supabaseURL, URL(string: "https://example.supabase.co"))
        XCTAssertEqual(config.supabaseAnonKey, "anon-key")
        XCTAssertTrue(config.isBackendConfigured)
    }

    func testMissingValuesFallBackSafely() {
        let config = AppConfiguration(infoDictionary: [:])
        XCTAssertEqual(config.environment, .development)
        XCTAssertNil(config.supabaseURL)
        XCTAssertNil(config.supabaseAnonKey)
        XCTAssertFalse(config.isBackendConfigured)
    }

    func testEmptyKeyMeansNotConfigured() {
        let config = AppConfiguration(infoDictionary: [
            "BindleEnvironment": "unknown",
            "BindleSupabaseURL": "http://127.0.0.1:54321",
            "BindleSupabaseAnonKey": "  ",
        ])
        XCTAssertEqual(config.environment, .development)
        XCTAssertFalse(config.isBackendConfigured)
    }
}
