import SwiftData
import XCTest
@testable import Bindle

/// The card page's rules (Chris, 2026-12-23): what Add to page offers, the
/// set behind a card, page links and preview sizes.
@MainActor
final class CardPageTests: XCTestCase {
    private var container: ModelContainer!
    private var store: BinderStore!

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        store = BinderStore(context: container.mainContext)
    }

    private func card(_ number: String, name: String = "Entei", variants: [String]? = nil) -> CardRef {
        CardRef(id: "neo3-\(number)", name: name, setName: "Neo Revelation", number: number, language: .en, variants: variants)
    }

    private let neo = CardSetSummary(id: "neo3", name: "Neo Revelation", language: .en)

    func testAddToPageLeavesOutMasterSetPages() {
        let mine = store.createBinder(title: "Beasts")
        store.addPage(to: mine)
        let set = store.createCompleteSet(neo, cards: [card("6")])
        let empty = store.createBinder(title: "Empty")
        XCTAssertEqual(AddToPageRules.binders([mine, set, empty]).map(\.title), ["Beasts", "Empty"])

        let own = store.addPage(to: set, title: "Extras")
        XCTAssertEqual(AddToPageRules.binders([mine, set]).map(\.title), ["Beasts"], "still a master set with a page of your own")

        own.sortOrder = -1
        XCTAssertEqual(AddToPageRules.binders([mine, set]).count, 2, "your own page first makes it your binder")
        XCTAssertEqual(AddToPageRules.pages(in: set).map(\.id), [own.id], "its set pages stay out")
    }

    func testAPageScanFindsTheSetPagesMissingItsCards() {
        let set = store.createCompleteSet(neo, cards: (1...12).map { card("\($0)") })
        let mine = store.createBinder(title: "Beasts")
        store.addPage(to: mine)
        let scanned = [card("1"), card("2"), card("99")]
        let found = AddToPageRules.setPages(wanting: scanned, in: [mine, set])
        XCTAssertEqual(found.map(\.page.id), [set.orderedPages[0].id])
        XCTAssertEqual(found.first?.count, 2)

        OwnedMoves(context: container.mainContext).cardsBecameOwned(scanned)
        XCTAssertTrue(AddToPageRules.setPages(wanting: scanned, in: [mine, set]).isEmpty, "nothing left to collect")
    }

    func testMasterSetSlotsAreOnlyThoseStillMissingTheCard() throws {
        let mine = store.createBinder(title: "Beasts")
        let page = store.addPage(to: mine)
        var grid = page.grid
        grid.setCard(card("6"), at: 0)
        page.grid = grid
        let set = store.createCompleteSet(neo, cards: [card("6", variants: ["holo", "reverse"]), card("7")], tier: .master)
        let pages = mine.pages + set.pages

        let slots = AddToPageRules.masterSetSlots(for: card("6"), in: pages)
        XCTAssertEqual(slots.map(\.binderTitle), [set.title, set.title], "one per printing, none from the wanted page")
        XCTAssertEqual(slots.compactMap(\.card.variantLabel).sorted(), ["Holo", "Reverse Holo"])
        XCTAssertTrue(AddToPageRules.masterSetSlots(for: card("99"), in: pages).isEmpty)

        let first = try XCTUnwrap(slots.first)
        _ = OwnedMoves(context: container.mainContext).markOwned(first)
        XCTAssertEqual(AddToPageRules.masterSetSlots(for: card("6"), in: pages).map(\.id), [slots[1].id])
    }

    func testFindsTheSetOfACard() async throws {
        let catalog = FixtureCardCatalog(cards: [card("6"), card("7")])
        let found = try await catalog.set(of: card("6"))
        XCTAssertEqual(found?.name, "Neo Revelation")
        let other = CardRef(id: "x", name: "Entei", setName: "Neo Revelation", number: "6", language: .ja)
        let missing = try await catalog.set(of: other)
        XCTAssertNil(missing, "a Japanese set is its own set")
    }

    func testPagesLinkNamesTheCardWithoutItsSuffix() {
        XCTAssertEqual(PagesWithCardSection.anyLabel(card("6", name: "Charizard ex")), "See pages with any Charizard")
        XCTAssertEqual(PagesWithCardSection.anyLabel(card("6", name: "Rare Candy")), "See pages with any Rare Candy")
        XCTAssertEqual(PagesWithCardSection.anyLabel(card("6", name: "Fire Energy")), "See pages with any Fire Energy")
    }

    func testPreviewWidthsAtOneHeight() {
        let widths = PageLayout.allCases.map { $0.previewWidth(forHeight: 148) }
        XCTAssertEqual(widths[0], widths[1], accuracy: 1, "2x2 and 3x3 pages are the same shape")
        XCTAssertGreaterThan(widths[2], widths[1], "4 across by 3 down is wider")
        XCTAssertEqual(widths[3], widths[1], accuracy: 2)
    }
}
