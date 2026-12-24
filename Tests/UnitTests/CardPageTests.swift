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

    // MARK: Owned and wishlist

    private func standing(_ card: CardRef) throws -> CardStanding {
        let context = container.mainContext
        return CardStanding(card: card, owned: OwnedLibrary(context: context).owned,
                            items: try context.fetch(FetchDescriptor<WishlistItem>()),
                            pages: try context.fetch(FetchDescriptor<Page>()))
    }

    func testACardCanBeWantedWithoutAPageAndOwningItTakesItOff() throws {
        XCTAssertFalse(try standing(card("6")).isOnWishlist)
        WishlistActions(context: container.mainContext).add(card("6"))
        XCTAssertTrue(try standing(card("6")).isAdded)
        XCTAssertFalse(try standing(card("7")).isOnWishlist)

        let moves = OwnedMoves(context: container.mainContext)
        let move = moves.cardsBecameOwned([card("6")])
        XCTAssertTrue(try standing(card("6")).isOwned)
        XCTAssertFalse(try standing(card("6")).offersWishlist, "a card you own isn't one you want")
        moves.undo(move)
        XCTAssertFalse(try standing(card("6")).isOwned)
        XCTAssertTrue(try standing(card("6")).isAdded, "Undo puts it back")
    }

    func testAPageThatWantsTheCardPutsItOnTheWishlist() throws {
        let binder = store.createBinder(title: "Beasts")
        for _ in 0..<2 {
            let page = store.addPage(to: binder)
            var grid = page.grid
            grid.setCard(card("6"), at: 0)
            page.grid = grid
            store.persist()
            XCTAssertTrue(try standing(card("6")).isOnWishlist)
            XCTAssertFalse(try standing(card("6")).isAdded)
        }
        XCTAssertEqual(try standing(card("6")).wishlistReason, "On your wishlist because it's wanted on 2 of your pages")
        OwnedMoves(context: container.mainContext).cardsBecameOwned([card("6")])
        XCTAssertNil(try standing(card("6")).wishlistReason)
    }

    func testAMasterSetDoesntStopYouAddingACardToTheWishlist() throws {
        _ = store.createCompleteSet(neo, cards: [card("6", variants: ["holo", "reverse"])], tier: .master)
        XCTAssertFalse(try standing(card("6")).isOnWishlist)

        let actions = WishlistActions(context: container.mainContext)
        actions.add(card("6").printing("holo"))
        XCTAssertTrue(try standing(card("6")).isAdded, "a card with no printing named stands for all of them")
        XCTAssertFalse(try standing(card("6").printing("reverse")).isAdded)
    }

    func testNotOwningACardOnNoPageSaysSo() {
        let moves = OwnedMoves(context: container.mainContext)
        moves.cardsBecameOwned([card("6")])
        let move = moves.disown(card("6"))
        XCTAssertEqual(OwnedMoveFeedback(card: card("6"), move: move).message, "Took Entei out of Owned")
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
