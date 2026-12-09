import XCTest
@testable import Bindle

final class DesignTokenTests: XCTestCase {
    func testHexParsing() {
        let rgb = RGB(hex: 0x334155)
        XCTAssertEqual(rgb.red, 0x33 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(rgb.green, 0x41 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(rgb.blue, 0x55 / 255.0, accuracy: 0.0001)
    }

    func testSpacingIsOnTheEightPointGrid() {
        for value in [BindleSpacing.xs, BindleSpacing.sm, BindleSpacing.md, BindleSpacing.lg, BindleSpacing.xl, BindleSpacing.pageMargin] {
            XCTAssertEqual(value.truncatingRemainder(dividingBy: 8), 0, "\(value) is off the 8pt grid")
        }
    }

    func testMinimumTapTarget() {
        XCTAssertGreaterThanOrEqual(BindleMetrics.minTapTarget, 44)
    }

    func testFiveTabsInOrder() {
        XCTAssertEqual(AppTab.allCases.map(\.title), ["Discover", "Search", "Binders", "Wishlist", "Profile"])
    }
}
