import XCTest
@testable import Bindle

final class BinderSpreadsTests: XCTestCase {
    private func sides(_ count: Int, canAdd: Bool) -> [[BinderSpreads.Side]] {
        BinderSpreads.spreads(pageCount: count, canAdd: canAdd).map { [$0.left, $0.right] }
    }

    func testPageOneFacesTheInsideCover() {
        XCTAssertEqual(sides(1, canAdd: false), [[.insideCover, .page(0)]])
    }

    func testLaterPagesPairEvenLeftOddRight() {
        // Pages 2|3 and 4|5, like a real binder.
        XCTAssertEqual(sides(5, canAdd: false), [
            [.insideCover, .page(0)],
            [.page(1), .page(2)],
            [.page(3), .page(4)],
        ])
    }

    func testAddPageTakesTheNextFreeSide() {
        XCTAssertEqual(sides(2, canAdd: true), [
            [.insideCover, .page(0)],
            [.page(1), .addPage],
        ])
        XCTAssertEqual(sides(3, canAdd: true), [
            [.insideCover, .page(0)],
            [.page(1), .page(2)],
            [.addPage, .blank],
        ])
    }

    func testEmptyBinder() {
        XCTAssertEqual(sides(0, canAdd: true), [[.insideCover, .addPage]])
        XCTAssertEqual(sides(0, canAdd: false), [[.insideCover, .blank]])
    }

    func testSpreadIDsAreStable() {
        XCTAssertEqual(BinderSpreads.spreads(pageCount: 4, canAdd: true).map(\.id), [0, 1, 2])
    }
}
