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
        DesignViewSetting.set(true, for: shown, defaults: defaults)
        XCTAssertTrue(DesignViewSetting.isOn(for: shown, defaults: defaults))
        XCTAssertFalse(DesignViewSetting.isOn(for: other, defaults: defaults))
    }

    func testTurningItOffIsRemembered() {
        let binder = UUID()
        DesignViewSetting.set(true, for: binder, defaults: defaults)
        DesignViewSetting.set(false, for: binder, defaults: defaults)
        XCTAssertFalse(DesignViewSetting.isOn(for: binder, defaults: defaults))
    }
}
