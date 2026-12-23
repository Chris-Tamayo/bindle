import XCTest
@testable import Bindle

final class CardBankTests: XCTestCase {
    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    func testAddSkipsDuplicatesAndStopsWhenFull() {
        var bank = CardBank()
        XCTAssertTrue(bank.add(card("a")))
        XCTAssertFalse(bank.add(card("a")), "a card is only in the bank once")
        for index in 1..<CardBank.limit { bank.add(card("\(index)")) }
        XCTAssertTrue(bank.isFull)
        XCTAssertFalse(bank.add(card("extra")))
        XCTAssertEqual(bank.cards.count, CardBank.limit)
    }

    func testOwnedOnlyFilter() {
        var bank = CardBank()
        bank.add(card("a"))
        bank.add(card("b"))
        XCTAssertEqual(bank.shown(ownedOnly: false, owned: OwnedSet(["b"])).map(\.id), ["a", "b"])
        XCTAssertEqual(bank.shown(ownedOnly: true, owned: OwnedSet(["b"])).map(\.id), ["b"])
    }

    func testPlaceIntoEmptyPocket() {
        var grid = PageGrid(layout: .pocket4)
        var bank = CardBank()
        bank.add(card("a"))
        CardBank.place("a", into: 2, state: .owned, grid: &grid, bank: &bank)
        XCTAssertEqual(grid.slots[2].card?.id, "a")
        XCTAssertEqual(grid.slots[2].state, .owned)
        XCTAssertTrue(bank.isEmpty)
    }

    func testPlaceOntoFilledPocketSwapsIntoTheBankSpot() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("old"), at: 0)
        var bank = CardBank()
        bank.add(card("x"))
        bank.add(card("new"))
        bank.add(card("y"))
        CardBank.place("new", into: 0, state: .wanted, grid: &grid, bank: &bank)
        XCTAssertEqual(grid.slots[0].card?.id, "new")
        XCTAssertEqual(bank.cards.map(\.id), ["x", "old", "y"], "the pushed-out card takes the bank card's place")
    }

    func testStashClearsThePocket() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("a"), at: 1, state: .owned)
        var bank = CardBank()
        CardBank.stash(1, grid: &grid, bank: &bank)
        XCTAssertTrue(grid.slots[1].isEmpty)
        XCTAssertEqual(bank.cards.map(\.id), ["a"])
        CardBank.stash(1, grid: &grid, bank: &bank)
        XCTAssertEqual(bank.cards.count, 1, "stashing an empty pocket does nothing")
    }

    func testStashIntoFullBankKeepsTheCard() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("keep"), at: 0)
        var bank = CardBank()
        for index in 0..<CardBank.limit { bank.add(card("\(index)")) }
        CardBank.stash(0, grid: &grid, bank: &bank)
        XCTAssertEqual(grid.slots[0].card?.id, "keep", "a full bank doesn't swallow the card")
    }

    func testPageStoresTheBankWithoutQueuingASync() {
        let page = Page(title: "Grass")
        page.needsSync = false
        var bank = page.bank
        bank.add(card("a"))
        page.bank = bank
        XCTAssertEqual(page.bank.cards.map(\.id), ["a"])
        XCTAssertFalse(page.needsSync)
        page.bank = CardBank()
        XCTAssertNil(page.bankData)
    }
}
