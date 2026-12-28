import XCTest
@testable import Bindle

final class PageGridTests: XCTestCase {
    private func card(_ id: String) -> CardRef {
        CardRef(id: id, name: "Card \(id)", setName: "Test", number: id, language: .en)
    }

    private func filled(_ layout: PageLayout, count: Int) -> PageGrid {
        var grid = PageGrid(layout: layout)
        for index in 0..<count { grid.setCard(card("\(index)"), at: index) }
        return grid
    }

    func testLayoutsHaveExpectedCapacity() {
        XCTAssertEqual(PageLayout.pocket4.capacity, 4)
        XCTAssertEqual(PageLayout.pocket9.capacity, 9)
        XCTAssertEqual(PageLayout.pocket12.capacity, 12)
        XCTAssertEqual(PageLayout.pocket12.columns, 4, "Vault X 12-pocket pages are 4 across")
        XCTAssertEqual(PageLayout.pocket12.rows, 3)
        XCTAssertEqual(PageLayout.default, .pocket9)
    }

    func testNewGridIsAllEmpty() {
        let grid = PageGrid(layout: .pocket12)
        XCTAssertEqual(grid.slots.count, 12)
        XCTAssertTrue(grid.slots.allSatisfy(\.isEmpty))
        XCTAssertEqual(grid.progress, PageProgress(owned: 0, wanted: 0, capacity: 12))
        XCTAssertFalse(grid.progress.isComplete)
    }

    func testAddedCardsStartWanted() {
        var grid = PageGrid()
        grid.setCard(card("a"), at: 0)
        XCTAssertEqual(grid.slots[0].state, .wanted)
        grid.setCard(card("b"), at: 1, state: .empty)
        XCTAssertEqual(grid.slots[1].state, .wanted, "A slot with a card is never empty")
    }

    func testMarkOwnedAndWantedUpdateProgress() {
        var grid = filled(.pocket9, count: 3)
        grid.markOwned(at: 0)
        grid.markOwned(at: 2)
        XCTAssertEqual(grid.progress.owned, 2)
        XCTAssertEqual(grid.progress.wanted, 1)
        XCTAssertEqual(grid.progress.label, "2/3 owned")
        XCTAssertEqual(grid.progress.fractionOwned, 2.0 / 3.0, accuracy: 0.0001)
        grid.markWanted(at: 0)
        XCTAssertEqual(grid.progress.owned, 1)
        grid.markOwned(at: 0)
        grid.markOwned(at: 1)
        XCTAssertTrue(grid.progress.isComplete)
    }

    func testMarkingEmptySlotDoesNothing() {
        var grid = PageGrid()
        grid.markOwned(at: 4)
        XCTAssertEqual(grid.slots[4], .empty)
    }

    func testClear() {
        var grid = filled(.pocket4, count: 2)
        grid.clear(at: 1)
        XCTAssertTrue(grid.slots[1].isEmpty)
        XCTAssertEqual(grid.slots[1].state, .empty)
    }

    func testMoveIntoEmptySlot() {
        var grid = filled(.pocket9, count: 1)
        grid.move(from: 0, to: 8)
        XCTAssertTrue(grid.slots[0].isEmpty)
        XCTAssertEqual(grid.slots[8].card?.id, "0")
    }

    func testMoveOntoFilledSlotSwapsAndKeepsStates() {
        var grid = filled(.pocket9, count: 2)
        grid.markOwned(at: 0)
        grid.move(from: 0, to: 1)
        XCTAssertEqual(grid.slots[0].card?.id, "1")
        XCTAssertEqual(grid.slots[0].state, .wanted)
        XCTAssertEqual(grid.slots[1].card?.id, "0")
        XCTAssertEqual(grid.slots[1].state, .owned)
    }

    /// Drag and drop keys pockets by card, so a committed swap keeps each card's identity.
    func testPocketKeysFollowCardsAcrossASwap() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("a"), at: 0)
        grid.setCard(card("b"), at: 1)
        grid.setCard(card("a"), at: 2)
        let before = pocketKeys(for: grid.slots)
        XCTAssertEqual(before, ["a#0", "b#0", "a#1", "empty-3"])
        XCTAssertEqual(Set(before).count, before.count, "keys are unique even with a repeated card")
        grid.move(from: 0, to: 1)
        XCTAssertEqual(pocketKeys(for: grid.slots), ["b#0", "a#0", "a#1", "empty-3"])
    }

    func testOutOfRangeActionsAreIgnored() {
        var grid = filled(.pocket4, count: 1)
        let before = grid
        grid.move(from: 0, to: 99)
        grid.setCard(card("x"), at: -1)
        grid.clear(at: 4)
        XCTAssertEqual(grid, before)
    }

    func testGrowingLayoutKeepsEveryCardInPlace() {
        var grid = filled(.pocket4, count: 4)
        grid.markOwned(at: 3)
        grid.changeLayout(to: .pocket12)
        XCTAssertEqual(grid.slots.count, 12)
        XCTAssertEqual(grid.cards.map(\.id), ["0", "1", "2", "3"])
        XCTAssertEqual(grid.slots[3].state, .owned)
    }

    func testShrinkingMovesOverflowIntoFreePockets() {
        var grid = PageGrid(layout: .pocket9)
        grid.setCard(card("a"), at: 0)
        grid.setCard(card("b"), at: 8)
        XCTAssertEqual(grid.cardsLost(changingTo: .pocket4), 0)
        grid.changeLayout(to: .pocket4)
        XCTAssertEqual(grid.slots.map { $0.card?.id }, ["a", "b", nil, nil])
    }

    func testShrinkingReportsAndDropsCardsThatDoNotFit() {
        var grid = filled(.pocket9, count: 6)
        XCTAssertEqual(grid.cardsLost(changingTo: .pocket4), 2)
        grid.changeLayout(to: .pocket4)
        XCTAssertEqual(grid.cards.map(\.id), ["0", "1", "2", "3"])
    }

    func testCardsRemovedNamesTheDroppedCards() {
        var grid = filled(.pocket9, count: 6)
        grid.clear(at: 1)
        XCTAssertEqual(grid.cardsRemoved(changingTo: .pocket4).map(\.id), ["5"])
        XCTAssertEqual(grid.cardsRemoved(changingTo: .pocket12), [])
    }

    func testCodableRoundTrip() throws {
        var grid = filled(.pocket12, count: 5)
        grid.markOwned(at: 2)
        let data = try JSONEncoder().encode(grid)
        XCTAssertEqual(try JSONDecoder().decode(PageGrid.self, from: data), grid)
    }

    func testThumbnailURLsAreTwoTierWebP() {
        let card = CardRef(
            id: "x", name: "Entei", setName: "S", number: "1", language: .en,
            imageBase: "https://assets.tcgdex.net/en/a/b/1"
        )
        XCTAssertEqual(card.thumbnailURL?.absoluteString, "https://assets.tcgdex.net/en/a/b/1/low.webp")
        XCTAssertEqual(card.detailImageURL?.absoluteString, "https://assets.tcgdex.net/en/a/b/1/high.webp")
        XCTAssertNil(CardRef(id: "y", name: "No image", setName: "S", number: "2", language: .ja).thumbnailURL)
    }

    func testTCGplayerImagesUseCDNSizes() {
        let card = CardRef(
            id: "x", name: "Accelgor", setName: "M7: Aura Seeker", number: "011", language: .ja,
            imageBase: "https://tcgplayer-cdn.tcgplayer.com/product/735176"
        )
        XCTAssertEqual(card.thumbnailURL?.absoluteString, "https://tcgplayer-cdn.tcgplayer.com/product/735176_400w.jpg")
        XCTAssertEqual(card.detailImageURL?.absoluteString, "https://tcgplayer-cdn.tcgplayer.com/product/735176_in_1000x1000.jpg")
    }

    func testCardCorpusImagesPutTheWidthBeforeTheID() {
        let card = CardRef(
            id: "x", name: "Pikachu", setName: "Promos", number: "1", language: .ja,
            imageBase: "https://img.cardcorpus.com/s1/9b3316cd77d17e70c95bf98843c835f6"
        )
        XCTAssertEqual(
            card.thumbnailURL?.absoluteString, "https://img.cardcorpus.com/s1/480/9b3316cd77d17e70c95bf98843c835f6.avif"
        )
        XCTAssertEqual(
            card.detailImageURL?.absoluteString, "https://img.cardcorpus.com/s1/960/9b3316cd77d17e70c95bf98843c835f6.avif"
        )
    }
}

final class PageProgressLabelTests: XCTestCase {
    func testBuilderLabelsCountEveryPocket() {
        let progress = PageProgress(owned: 6, wanted: 2, capacity: 9)
        XCTAssertEqual(progress.pageLabel, "6 of 9 owned")
        XCTAssertEqual(progress.remainingLabel, "2 needed · 1 open pocket")
        XCTAssertEqual(progress.fractionOfPage, 6.0 / 9.0, accuracy: 0.0001)
        XCTAssertEqual(PageProgress(owned: 9, wanted: 0, capacity: 9).remainingLabel, "Complete")
        XCTAssertEqual(PageProgress(owned: 0, wanted: 0, capacity: 4).remainingLabel, "4 open pockets")
    }
}

final class BuilderTitleTests: XCTestCase {
    func testDefaultTitleShowsThePagePosition() {
        let heading = BuilderTitle(pageTitle: "Page 3", index: 2, count: 12)
        XCTAssertEqual(heading, BuilderTitle(pageTitle: "Page 3", index: 2, count: 12))
        XCTAssertEqual(heading.title, "Page 3 of 12")
        XCTAssertNil(heading.subtitle, "no binder name and nothing repeated")
        XCTAssertEqual(BuilderTitle(pageTitle: "Page 3", index: 5, count: 12).title, "Page 6 of 12",
                       "after a move the position is right, not the old default name")
    }

    func testRenamedPageKeepsItsName() {
        let heading = BuilderTitle(pageTitle: "Starters", index: 0, count: 3)
        XCTAssertEqual(heading.title, "Starters")
        XCTAssertEqual(heading.subtitle, "Page 1 of 3")
        XCTAssertNil(BuilderTitle(pageTitle: "Starters", index: 0, count: 1).subtitle)
    }

    func testSinglePage() {
        let single = BuilderTitle(pageTitle: "Page 1", index: 0, count: 1)
        XCTAssertEqual(single.title, "Page 1")
        XCTAssertNil(single.subtitle)
        XCTAssertFalse(BuilderTitle.isDefaultTitle("Page"))
        XCTAssertFalse(BuilderTitle.isDefaultTitle("Page two"))
    }
}
