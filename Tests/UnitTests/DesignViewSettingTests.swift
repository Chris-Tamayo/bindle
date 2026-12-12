import XCTest
@testable import Bindle

final class DesignViewSettingTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "DesignViewSettingTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testOffByDefaultAndWithoutBinder() {
        XCTAssertFalse(DesignViewSetting.isOn(for: UUID(), defaults: defaults))
        XCTAssertFalse(DesignViewSetting.isOn(for: nil, defaults: defaults))
    }

    func testRememberedPerBinder() {
        let shown = UUID()
        let other = UUID()
        defaults.set(true, forKey: DesignViewSetting.key(for: shown))
        XCTAssertTrue(DesignViewSetting.isOn(for: shown, defaults: defaults))
        XCTAssertFalse(DesignViewSetting.isOn(for: other, defaults: defaults))
    }
}
