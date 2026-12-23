import XCTest
@testable import Bindle

final class PageSplitTests: XCTestCase {
    func testNinePocketCellsRowByRow() {
        let cells = PageSplit.cells(in: CGSize(width: 900, height: 1200), layout: .pocket9, inset: 0)
        XCTAssertEqual(cells.count, 9)
        XCTAssertEqual(cells[0], CGRect(x: 0, y: 0, width: 300, height: 400))
        XCTAssertEqual(cells[2], CGRect(x: 600, y: 0, width: 300, height: 400), "row by row from the top left")
        XCTAssertEqual(cells[3], CGRect(x: 0, y: 400, width: 300, height: 400))
        XCTAssertEqual(cells[8], CGRect(x: 600, y: 800, width: 300, height: 400))
    }

    func testFourAndTwelvePocketGrids() {
        let four = PageSplit.cells(in: CGSize(width: 800, height: 1000), layout: .pocket4, inset: 0)
        XCTAssertEqual(four.count, 4)
        XCTAssertEqual(four[1], CGRect(x: 400, y: 0, width: 400, height: 500))
        let twelve = PageSplit.cells(in: CGSize(width: 1200, height: 1200), layout: .pocket12, inset: 0)
        XCTAssertEqual(twelve.count, 12)
        XCTAssertEqual(twelve[3], CGRect(x: 900, y: 0, width: 300, height: 400), "4 across, like Vault X")
        XCTAssertEqual(twelve[11], CGRect(x: 900, y: 800, width: 300, height: 400), "3 rows of 4")
    }

    func testCellsAreInsetFromTheSeams() {
        let cell = PageSplit.cells(in: CGSize(width: 900, height: 1200), layout: .pocket9)[4]
        XCTAssertTrue(CGRect(x: 300, y: 400, width: 300, height: 400).contains(cell))
        XCTAssertLessThan(cell.width, 300)
        XCTAssertEqual(cell.midX, 450, accuracy: 0.01)
    }

    func testCardRectsGoToThePocketTheirCentreIsIn() {
        let size = CGSize(width: 900, height: 1200)
        let pikachu = CGRect(x: 20, y: 20, width: 260, height: 360)
        let artBox = CGRect(x: 60, y: 80, width: 180, height: 120)
        let eevee = CGRect(x: 20, y: 420, width: 260, height: 360)
        let offPage = CGRect(x: 950, y: 10, width: 100, height: 100)
        let assigned = PageSplit.assign([artBox, pikachu, eevee, offPage], in: size, layout: .pocket9)
        XCTAssertEqual(assigned[0], pikachu, "the card, not its art box: the bigger rect wins")
        XCTAssertEqual(assigned[3], eevee)
        XCTAssertEqual(assigned.count, 2, "rects off the page are dropped; empty pockets get none")
    }

    func testTwoCardsSideBySideAreNotOneCard() {
        let both = CGRect(x: 310, y: 310, width: 580, height: 400)
        let one = CGRect(x: 310, y: 310, width: 280, height: 390)
        XCTAssertEqual(PageSplit.assign([both, one], in: CGSize(width: 900, height: 1257), layout: .pocket9).count, 1)
        XCTAssertTrue(PageSplit.assign([both], in: CGSize(width: 900, height: 1257), layout: .pocket9).isEmpty)
    }

    func testPageAspectFollowsTheCardShape() {
        XCTAssertEqual(PageSplit.pageAspect(.pocket9), 63.0 / 88.0, accuracy: 0.0001)
        XCTAssertEqual(PageSplit.pageAspect(.pocket12), (4 * 63.0) / (3 * 88.0), accuracy: 0.0001)
    }
}

final class PageScanPlacementTests: XCTestCase {
    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: id, setName: "Base", number: "1", language: .en)
    }

    func testCardsKeepTheirScannedPocketsOnAnEmptyPage() {
        let result = PageScanPlacement.place([(pocket: 0, card: card("a")), (pocket: 4, card: card("b"))],
                                             on: PageGrid(layout: .pocket9))
        XCTAssertEqual(result.placed.map(\.pocket), [0, 4])
        XCTAssertEqual(result.grid.slots[4].card?.id, "b")
        XCTAssertEqual(result.grid.slots[4].state, .owned)
        XCTAssertTrue(result.skipped.isEmpty)
    }

    func testAWantedPocketWithTheSameCardIsMarkedOwned() {
        var grid = PageGrid(layout: .pocket9)
        grid.setCard(card("a"), at: 7, state: .wanted)
        let result = PageScanPlacement.place([(pocket: 0, card: card("a"))], on: grid)
        XCTAssertEqual(result.placed.map(\.pocket), [7])
        XCTAssertEqual(result.grid.slots[7].state, .owned)
        XCTAssertTrue(result.grid.slots[0].isEmpty, "not added a second time")
    }

    func testTakenPocketsMoveToTheFirstEmptyAndAFullPageSkips() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("x"), at: 0, state: .owned)
        grid.setCard(card("y"), at: 1, state: .owned)
        let result = PageScanPlacement.place([
            (pocket: 0, card: card("a")), (pocket: 3, card: card("b")), (pocket: 1, card: card("c")),
        ], on: grid)
        XCTAssertEqual(result.placed.map(\.pocket), [2, 3])
        XCTAssertEqual(result.skipped.map(\.id), ["c"])
        XCTAssertEqual(result.grid.slots[0].card?.id, "x", "your cards stay put")
    }

    func testFillingABlankPageKeepsPocketsRepeatsAndWhatYouOwn() {
        let picks = [(pocket: 0, card: card("a")), (pocket: 2, card: card("a")), (pocket: 3, card: card("b"))]
        let mine = PageScanPlacement.fill(picks, layout: .pocket4, marksOwned: true, owned: OwnedSet())
        XCTAssertEqual(mine.slots.map { $0.card?.id }, ["a", nil, "a", "b"])
        XCTAssertEqual(mine.slots.map(\.state), [.owned, .empty, .owned, .owned])
        let notMine = PageScanPlacement.fill(picks, layout: .pocket4, marksOwned: false, owned: OwnedSet(["b"]))
        XCTAssertEqual(notMine.slots.map(\.state), [.wanted, .empty, .wanted, .owned], "a card you own stays owned")
    }
}

@MainActor
final class PageScanModelTests: XCTestCase {
    private func reading(_ index: Int, _ name: String? = nil, _ number: String? = nil, _ total: String? = nil) -> PocketReading {
        PocketReading(index: index, photo: UIImage(), reading: ScanReading(name: name, number: number, total: total))
    }

    func testConfidentPocketsArePickedLowConfidenceAsksEmptyIsLeft() async {
        let model = PageScanModel(catalog: FixtureCardCatalog.shared, loadImage: { _ in nil })
        await model.match([
            reading(0, "Pikachu", "58", "102"),
            reading(1),
            reading(2, "Gengar"),
            reading(3, "Zzzzzz"),
        ])
        XCTAssertEqual(model.phase, .review)
        let pockets = model.pockets
        XCTAssertEqual(pockets[0].chosen?.id, "base1-58")
        XCTAssertTrue(pockets[0].include)
        XCTAssertEqual(pockets[1].status, .empty)
        XCTAssertFalse(pockets[1].needsReview)
        XCTAssertEqual(pockets[2].status, .matched)
        XCTAssertNil(pockets[2].chosen, "a name alone could be several Gengars: ask, don't guess")
        XCTAssertGreaterThan(pockets[2].candidates.count, 1)
        XCTAssertEqual(pockets[3].status, .noMatch)
        XCTAssertEqual(model.reviewCount, 2)
        XCTAssertEqual(model.selected.map(\.index), [0], "only confirmed cards are added")

        model.pick(pockets[2].candidates[0].card, forPocket: 2)
        XCTAssertEqual(model.selected.map(\.index), [0, 2])
        model.setIncluded(false, pocket: 0)
        XCTAssertEqual(model.selected.map(\.index), [2])
    }

    func testCardsYouOwnAndRepeatsWaitForAnOptIn() async {
        let model = PageScanModel(catalog: FixtureCardCatalog.shared, owned: { OwnedSet(["base1-4"]) }, loadImage: { _ in nil })
        await model.match([
            reading(0, "Charizard", "4", "102"),
            reading(1, "Pikachu", "58", "102"),
            reading(2, "Pikachu", "58", "102"),
        ])
        XCTAssertTrue(model.pockets[0].alreadyOwned)
        XCTAssertFalse(model.pockets[0].include, "already owned: not added again unless turned on")
        XCTAssertTrue(model.pockets[1].include)
        XCTAssertFalse(model.pockets[2].include, "the same card twice: the second waits")
        model.setIncluded(true, pocket: 0)
        XCTAssertEqual(model.selected.map(\.index), [0, 1])
    }

    func testFillingAPageTakesEveryMatchAndCountsTheRest() async {
        let model = PageScanModel(catalog: FixtureCardCatalog.shared, layout: .pocket4, fillsPage: true,
                                  owned: { OwnedSet(["base1-4"]) }, loadImage: { _ in nil })
        XCTAssertTrue(model.marksOwned)
        await model.match([
            reading(0, "Charizard", "4", "102"),
            reading(1, "Pikachu", "58", "102"),
            reading(2, "Pikachu", "58", "102"),
            reading(3, "Zzzzzz"),
        ])
        XCTAssertEqual(model.selected.map(\.index), [0, 1, 2], "cards you own and repeats are on the real page too")
        XCTAssertTrue(model.pockets[0].alreadyOwned)
        XCTAssertEqual(model.leftEmpty, 1)
        model.setIncluded(false, pocket: 0)
        XCTAssertEqual(model.leftEmpty, 2)
    }
}
