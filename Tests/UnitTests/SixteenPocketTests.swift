import SwiftData
import UIKit
import XCTest
@testable import Bindle

/// 16-pocket (4x4) pages, the PRD's fourth layout, wherever 4, 9 and 12 work.
@MainActor
final class SixteenPocketTests: XCTestCase {
    private func card(_ number: Int) -> CardRef {
        CardRef(id: "base1-\(number)", name: "Card \(number)", setName: "Base Set", number: "\(number)", language: .en)
    }

    func testLayoutIsFourByFour() throws {
        XCTAssertEqual(PageLayout.allCases, [.pocket4, .pocket9, .pocket12, .pocket16])
        XCTAssertEqual(PageLayout.pocket16.rows, 4)
        XCTAssertEqual(PageLayout.pocket16.columns, 4)
        XCTAssertEqual(PageLayout.pocket16.title, "16-pocket")
        let decoded = try JSONDecoder().decode(PageGrid.self, from: Data(#"{"layout":"pocket16","slots":[]}"#.utf8))
        XCTAssertEqual(decoded.layout, .pocket16)
        XCTAssertEqual(PageGrid(layout: decoded.layout, slots: decoded.slots).slots.count, 16, "a short grid fills up to 16 pockets")
    }

    func testChangingLayoutKeepsCardsAndWarnsGoingDown() {
        var grid = PageGrid(layout: .pocket16)
        for index in 0..<16 { grid.setCard(card(index + 1), at: index) }
        XCTAssertEqual(grid.layoutWarning(changingTo: .pocket12).isEmpty, false, "4 cards won't fit")
        var nine = PageGrid(layout: .pocket9)
        for index in 0..<9 { nine.setCard(card(index + 1), at: index) }
        nine.changeLayout(to: .pocket16)
        XCTAssertEqual(nine.cards.count, 9, "going up keeps every card")
        XCTAssertEqual(nine.slots.count, 16)
        grid.changeLayout(to: .pocket12)
        XCTAssertEqual(grid.cards.map(\.number), (1...12).map(String.init))
    }

    func testPageScanSplitsSixteenPockets() {
        let size = CGSize(width: 400, height: 560)
        let cells = PageSplit.cells(in: size, layout: .pocket16, inset: 0)
        XCTAssertEqual(cells.count, 16)
        XCTAssertEqual(cells[5], CGRect(x: 100, y: 140, width: 100, height: 140), "row 2, column 2")
        let assigned = PageSplit.assign([CGRect(x: 310, y: 430, width: 80, height: 110)], in: size, layout: .pocket16)
        XCTAssertEqual(Array(assigned.keys), [15], "bottom right is pocket 16")
        XCTAssertEqual(PageSplit.pageAspect(.pocket16), (4 * 63) / (4 * 88.0), accuracy: 0.0001)
    }

    func testMasterSetFillsSixteenPocketPages() throws {
        let container = try ModelContainer(for: Binder.self, Page.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let store = BinderStore(context: container.mainContext)
        let set = CardSetSummary(id: "base1", name: "Base Set", language: .en)
        let binder = store.createCompleteSet(set, cards: (1...40).map(card), layout: .pocket16)
        XCTAssertEqual(binder.defaultLayout, .pocket16)
        XCTAssertEqual(binder.orderedPages.map { $0.grid.cards.count }, [16, 16, 8])
    }

    func testArrangePacksSixteenPocketPages() throws {
        var big = PageGrid(layout: .pocket16)
        for index in 0..<10 { big.setCard(card(20 - index), at: index * 3 / 2) }
        var small = PageGrid(layout: .pocket4)
        small.setCard(card(1), at: 3)
        let arranged = try XCTUnwrap(BinderArrangement.arrange([big, small], by: .set))
        XCTAssertEqual(arranged.map(\.layout), [.pocket16, .pocket4], "every page keeps its pocket count")
        XCTAssertEqual(arranged[0].cards.count, 11, "packed from the first pocket")
        XCTAssertEqual(arranged[0].slots.prefix(11).allSatisfy { !$0.isEmpty }, true)
        XCTAssertEqual(arranged[1].cards.count, 0)
    }

    @MainActor
    func testExportDrawsSixteenPockets() throws {
        var grid = PageGrid(layout: .pocket16)
        grid.setCard(card(1), at: 15, state: .owned)
        let image = try XCTUnwrap(PageImageExport.render(ExportedPage(title: "Big", binderTitle: nil, creator: nil, grid: grid)))
        XCTAssertEqual(image.size.width, PageImageExport.width)
    }
}
