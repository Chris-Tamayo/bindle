import SwiftData
import XCTest
@testable import Bindle

private func card(_ id: String, _ name: String = "Card", set: String = "Neo Revelation", number: String = "1") -> CardRef {
    CardRef(id: id, name: name, setName: set, number: number, language: .en)
}

private func price(_ key: String, _ amount: Decimal) -> CardPrice {
    CardPrice(key: key, variant: "holofoil", currency: "USD", marketPrice: amount, updatedAt: .now)
}

final class PageValueTests: XCTestCase {
    /// PRD: ownedValue, costToComplete, pageValue and coverage; unpriced cards excluded, never $0.
    func testFormulaExcludesUnpricedCards() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("a"), at: 0, state: .owned)
        grid.setCard(card("b"), at: 1, state: .wanted)
        grid.setCard(card("c"), at: 2, state: .wanted)
        let prices = ["a": price("a", 10), "b": price("b", Decimal(string: "5.40")!)]

        let value = PageValue(grid: grid, prices: prices)

        XCTAssertEqual(value.ownedValue, 10)
        XCTAssertEqual(value.costToComplete, Decimal(string: "5.40")!)
        XCTAssertEqual(value.pageValue, Decimal(string: "15.40")!)
        XCTAssertEqual(value.coverage, 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(value.costLabel, "$5.40 to complete")
        XCTAssertEqual(value.totalLabel, "$15.40 total")
        XCTAssertEqual(value.coverageNote, "Based on 1 of 2 missing cards")
    }

    func testNoPricesMeansNoLabelsNotZero() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("a"), at: 0, state: .wanted)
        let value = PageValue(grid: grid, prices: [:])
        XCTAssertNil(value.costLabel)
        XCTAssertNil(value.totalLabel)
        XCTAssertNil(value.coverageNote)
    }

    func testCompletePageHasNoCostLabel() {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("a"), at: 0, state: .owned)
        let value = PageValue(grid: grid, prices: ["a": price("a", 86)])
        XCTAssertNil(value.costLabel)
        XCTAssertEqual(value.totalLabel, "$86 total")
    }

    func testACardInTwoPocketsCountsOnce() {
        var grid = PageGrid(layout: .pocket4)
        for index in 0..<2 { grid.setCard(card("a"), at: index, state: .owned) }
        for index in 2..<4 { grid.setCard(card("b"), at: index, state: .wanted) }
        let value = PageValue(grid: grid, prices: ["a": price("a", 10), "b": price("b", 4)])
        XCTAssertEqual(value.ownedValue, 10)
        XCTAssertEqual(value.costToComplete, 4)
        XCTAssertNil(value.coverageNote)
    }

    func testAddingValues() {
        var first = PageGrid(layout: .pocket4)
        first.setCard(card("a"), at: 0, state: .wanted)
        var second = PageGrid(layout: .pocket4)
        second.setCard(card("b"), at: 0, state: .wanted)
        let prices = ["a": price("a", 20), "b": price("b", 22)]
        let total = PageValue(adding: [PageValue(grid: first, prices: prices), PageValue(grid: second, prices: prices)])
        XCTAssertEqual(total.costToComplete, 42)
        XCTAssertEqual(total.wantedSlots, 2)
    }

    func testMoneyFormat() {
        XCTAssertEqual(Money.format(86), "$86")
        XCTAssertEqual(Money.format(Decimal(string: "5.4")!), "$5.40")
        XCTAssertEqual(Money.format(Decimal(string: "142.5")!), "$142.50")
        XCTAssertEqual(Money.format(3), "$3.00")
    }

    func testVariantLabels() {
        let row = { (variant: String) in
            PriceDetail(source: "tcgplayer", variant: variant, currency: "USD", marketPrice: 1, lowPrice: nil, updatedAt: .now)
        }
        XCTAssertEqual(row("reverse-holofoil").variantLabel, "Reverse holofoil")
        XCTAssertEqual(row("1stEditionHolofoil").variantLabel, "1st edition holofoil")
        XCTAssertEqual(row("normal").sourceLabel, "TCGplayer")
    }

    func testPriceDecodesFromServer() throws {
        let json = """
        [{"key":"neo3-6","cardId":"9a0a7f8e-1111-2222-3333-444455556666","variant":"holofoil",
          "currency":"USD","marketPrice":52.35,"updatedAt":"2026-12-08T20:07:54+00:00"}]
        """
        let rows = try SupabaseDate.decoder.decode([CardPrice].self, from: Data(json.utf8))
        XCTAssertEqual(rows.first?.key, "neo3-6")
        XCTAssertEqual(Money.format(rows[0].marketPrice), "$52.35")
    }
}

final class CountingPrices: PriceService, @unchecked Sendable {
    var requests: [[String]] = []
    var table: [String: Decimal] = [:]
    var delay: Duration?

    func prices(for cards: [CardRef]) async throws -> [String: CardPrice] {
        requests.append(cards.map(\.id))
        if let delay { try await Task.sleep(for: delay) }
        return Dictionary(uniqueKeysWithValues: cards.compactMap { card in table[card.id].map { (card.id, price(card.id, $0)) } })
    }
    func detail(for card: CardRef) async throws -> [PriceDetail] { [] }
    func buyLinks(for card: CardRef) async throws -> [BuyLink] { [] }
    func recordClick(_ link: BuyLink, card: CardRef) async {}
}

@MainActor
final class PriceStoreTests: XCTestCase {
    func testLoadsEachCardOnce() async {
        let service = CountingPrices()
        service.table = ["a": 3]
        let store = PriceStore(service: service)
        await store.load([card("a"), card("b")])
        await store.load([card("a"), card("b"), card("c")])
        XCTAssertEqual(service.requests, [["a", "b"], ["c"]])
        XCTAssertEqual(store.price(for: card("a"))?.marketPrice, 3)
        XCTAssertNil(store.price(for: card("b")))
    }

    /// Rows show a skeleton until the fetch finishes, then a price or "No price data".
    func testLoadingUntilFetchFinishes() async {
        let service = CountingPrices()
        service.table = ["a": 3]
        let store = PriceStore(service: service)
        XCTAssertTrue(store.isLoading(card("a")))
        await store.load([card("a"), card("b")])
        XCTAssertFalse(store.isLoading(card("a")), "priced")
        XCTAssertFalse(store.isLoading(card("b")), "finished with no price")
        XCTAssertTrue(store.isLoading(card("c")), "never asked for")
    }

    /// A screen going away mid-fetch doesn't cut the fetch short, so the card
    /// keeps its skeleton and then gets its price, never a false "No price data".
    func testCancelledCallerStillGetsThePrice() async {
        let service = CountingPrices()
        service.table = ["a": 3]
        service.delay = .milliseconds(200)
        let store = PriceStore(service: service)
        let caller = Task { await store.load([card("a")]) }
        try? await Task.sleep(for: .milliseconds(20))
        caller.cancel()
        XCTAssertTrue(store.isLoading(card("a")), "still loading after the caller is cancelled")
        await caller.value
        XCTAssertEqual(store.price(for: card("a"))?.marketPrice, 3)
        XCTAssertFalse(store.isLoading(card("a")))
    }
}

final class SupabasePriceTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    func testCardPricesSendsReferencesWithoutUserToken() async throws {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("[]".utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        var tcg = card("uuid-1", "Entei")
        tcg.tcgdexId = "neo3-6"

        _ = try await SupabasePriceService(http: http).prices(for: [tcg, tcg])

        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/card_prices")
        XCTAssertNil(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        let refs = try XCTUnwrap(body["refs"] as? [[String: String]])
        XCTAssertEqual(refs.count, 1, "duplicates are sent once")
        XCTAssertEqual(refs.first?["tcgdexId"], "neo3-6")
        XCTAssertEqual(refs.first?["key"], "uuid-1")
    }
}

final class WishlistTests: XCTestCase {
    private let pageID = UUID()

    private func entries() -> [WishlistEntry] {
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("a", "Entei", number: "6"), at: 0, state: .wanted)
        grid.setCard(card("b", "Raikou", number: "10"), at: 1, state: .owned)
        grid.setCard(card("c", "Celebi", set: "Neo Discovery", number: "2"), at: 2, state: .wanted)
        let page = WishlistPage(id: pageID, title: "Beasts", binderTitle: "Neo", grid: grid, updatedAt: Date(timeIntervalSince1970: 10))
        let item = WishlistStandalone(id: UUID(), card: card("d", "Lugia", number: "9"), createdAt: Date(timeIntervalSince1970: 20))
        return Wishlist.entries(pages: [page], items: [item])
    }

    func testEveryWantedSlotPlusStandalone() {
        XCTAssertEqual(entries().map(\.card.name), ["Entei", "Celebi", "Lugia"], "owned cards aren't wanted")
    }

    func testOneListWithTotalAndWhereEachCardIsWanted() {
        let prices = ["a": price("a", 50), "d": price("d", 30)]
        let list = Wishlist.sorted(entries(), by: .priceHigh, prices: prices)
        XCTAssertEqual(list.map(\.card.name), ["Entei", "Lugia", "Celebi"], "unpriced last")
        XCTAssertEqual(list.map(\.location), ["Neo · Beasts", nil, "Neo · Beasts"], "standalone cards have no place")
        let total = Wishlist.total(entries(), prices: prices)
        XCTAssertEqual(total.amount, 80)
        XCTAssertEqual(total.priced, 2)

        let twice = entries() + entries()
        XCTAssertEqual(Wishlist.cardCount(twice), 3, "a card wanted on two pages is one card")
        XCTAssertEqual(Wishlist.total(twice, prices: prices).amount, 80)
        XCTAssertEqual(Wishlist.total(twice, prices: prices).priced, 2)
    }

    func testFiltersBySetPriceBandAndLanguage() {
        let prices = ["a": price("a", 50), "c": price("c", 5), "d": price("d", 30)]
        let names = { (filter: WishlistFilter) in self.entries().filter { filter.matches($0, prices: prices) }.map(\.card.name) }
        XCTAssertEqual(names(WishlistFilter(setName: "Neo Discovery")), ["Celebi"])
        XCTAssertEqual(names(WishlistFilter(price: .from20to50)), ["Lugia"], "$50 is in the next band")
        XCTAssertEqual(names(WishlistFilter(price: .over50)), ["Entei"])
        XCTAssertEqual(names(WishlistFilter(language: .ja)), [])
        XCTAssertFalse(WishlistPriceRange.under5.contains(nil), "unpriced cards are never in a price band")
        XCTAssertEqual(WishlistFilter(language: .ja, price: .under5).summary, "JP · Under $5")
        XCTAssertEqual(Wishlist.sorted(entries(), by: .binder, prices: [:]).last?.card.name, "Lugia", "standalone cards last")
    }

    func testSorts() {
        let prices = ["a": price("a", 50), "c": price("c", 5), "d": price("d", 30)]
        XCTAssertEqual(Wishlist.sorted(entries(), by: .priceLow, prices: prices).map(\.card.name), ["Celebi", "Lugia", "Entei"])
        XCTAssertEqual(Wishlist.sorted(entries(), by: .recent, prices: [:]).first?.card.name, "Lugia")
        XCTAssertEqual(Wishlist.sorted(entries(), by: .set, prices: [:]).map(\.card.name), ["Celebi", "Entei", "Lugia"])
    }

    /// Binder and page sorts read names naturally, keep pocket order on a
    /// page, and put standalone cards last.
    func testBinderAndPageSorts() {
        func page(_ title: String, binder: String, _ cards: [CardRef]) -> WishlistPage {
            var grid = PageGrid(layout: .pocket4)
            for (index, card) in cards.enumerated() { grid.setCard(card, at: index, state: .wanted) }
            return WishlistPage(id: UUID(), title: title, binderTitle: binder, grid: grid, updatedAt: .now)
        }
        let pages = [
            page("Page 10", binder: "Pulls", [card("p10", "Mew")]),
            page("Page 2", binder: "Pulls", [card("p2a", "Zapdos"), card("p2b", "Abra")]),
            page("Page 1", binder: "Kanto", [card("k1", "Onix")])
        ]
        let item = WishlistStandalone(id: UUID(), card: card("s", "Aerodactyl"), createdAt: .now)
        let all = Wishlist.entries(pages: pages, items: [item])
        XCTAssertEqual(Wishlist.sorted(all, by: .binder, prices: [:]).map(\.card.name),
                       ["Onix", "Zapdos", "Abra", "Mew", "Aerodactyl"])
        XCTAssertEqual(Wishlist.sorted(all, by: .page, prices: [:]).map(\.card.name),
                       ["Onix", "Zapdos", "Abra", "Mew", "Aerodactyl"])
        XCTAssertEqual(Wishlist.sorted(all, by: .binder, prices: [:]).first?.location, "Kanto · Page 1")
    }

    func testBinderMissingListGroupsBySet() {
        let groups = Wishlist.groupsBySet(entries(), sort: .set, prices: [:])
        XCTAssertEqual(groups.map(\.title), ["Neo Discovery", "Neo Revelation"])
        XCTAssertEqual(groups[1].totalLabel, "No price data")
    }

    func testChecklistText() {
        let prices = ["a": price("a", 50)]
        let text = Wishlist.checklist(Wishlist.sorted(entries(), by: .set, prices: prices), prices: prices)
        XCTAssertTrue(text.contains("☐ Entei · Neo Revelation #6 · EN — $50 (Neo · Beasts)"))
        XCTAssertEqual(text.components(separatedBy: "\n").count, 3, "one line per card")
    }

    func testSetOrder() {
        let cards = [card("1", number: "TG01"), card("2", number: "10"), card("3", number: "2"), card("4", number: "SV-P")]
        XCTAssertEqual(cards.sorted(by: CardRef.setOrder).map(\.number), ["2", "10", "SV-P", "TG01"])
    }

    /// Vintage Japanese sets print no numbers: those cards keep the catalog's order.
    func testCardsWithoutNumbersKeepCatalogOrder() {
        let cards = [
            card("1", "Weedle", number: ""), card("2", "Bellsprout", number: ""), card("3", "Pikachu", number: "5"),
            card("4", "Potion", number: ""), card("5", "Abra", number: "2"),
        ]
        XCTAssertEqual(CardRef.inSetOrder(cards).map(\.id), ["5", "3", "1", "2", "4"])
    }

    func testNoPhotoCardFaceReadsNameSetAndState() {
        let numberless = card("1", "Bellsprout", set: "Pokemon Jungle", number: "")
        XCTAssertEqual(NoPhotoCardFace.accessibilityText(card: numberless, reason: .noPhoto), "Bellsprout, Pokemon Jungle, no photo yet")
        let numbered = card("2", "Entei", number: "6")
        XCTAssertEqual(NoPhotoCardFace.accessibilityText(card: numbered, reason: .failedToLoad),
                       "Entei, Neo Revelation · 6, photo didn't load")
        XCTAssertNil(numberless.thumbnailURL, "no image base, so the face shows instead of a download")
    }

    func testShortSetNameLeadsWithTheDeck() {
        XCTAssertEqual(CardRef.shortSetName("2019 World Championships Deck: Fire Box"), "Fire Box, Worlds 2019")
        XCTAssertEqual(CardRef.shortSetName("Play! Pokémon Prize Pack Series Two"), "Prize Pack Series Two")
        XCTAssertEqual(CardRef.shortSetName("Scarlet & Violet 151"), "Scarlet & Violet 151")
    }

    func testLabelsForCardsWithoutNumbers() {
        let numberless = card("1", "Bellsprout", set: "Pokemon Jungle", number: "")
        XCTAssertEqual(numberless.subtitle, "Pokemon Jungle")
        XCTAssertEqual(numberless.setAndNumber, "Pokemon Jungle")
        XCTAssertEqual(numberless.shortLabel, "Bellsprout")
        let numbered = card("2", "Entei", number: "6")
        XCTAssertEqual(numbered.subtitle, "Neo Revelation #6")
        XCTAssertEqual(numbered.setAndNumber, "Neo Revelation · 6")
        XCTAssertEqual(numbered.shortLabel, "#6")
    }
}

@MainActor
final class WishlistActionsTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func makePages() -> (Page, Page) {
        let store = BinderStore(context: context)
        let binder = store.createBinder(title: "B")
        let first = store.addPage(to: binder, title: "One")
        let second = store.addPage(to: binder, title: "Two")
        var grid = PageGrid(layout: .pocket4)
        grid.setCard(card("entei", "Entei"), at: 0)
        first.grid = grid
        second.grid = grid
        return (first, second)
    }

    func testMarkObtainedOwnsTheCardOnEveryPage() {
        let (first, second) = makePages()
        let actions = WishlistActions(context: context)
        XCTAssertEqual(actions.matchingSlotCount(for: card("entei")), 2)
        let entry = WishlistEntry(source: .slot(pageID: first.id, index: 0), card: card("entei", "Entei"),
                                  pageTitle: "One", binderTitle: "B", addedAt: .now)
        actions.markObtained(entry)
        XCTAssertEqual(first.grid.progress.owned, 1)
        XCTAssertEqual(second.grid.progress.owned, 1)
    }

    func testStandaloneObtainedIsRemoved() throws {
        let actions = WishlistActions(context: context)
        actions.add(card("lugia", "Lugia"))
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<WishlistItem>()).first)
        XCTAssertEqual(item.card?.name, "Lugia")
        actions.markObtained(WishlistEntry(source: .standalone(itemID: item.id), card: card("lugia"), pageTitle: nil,
                                           binderTitle: nil, addedAt: .now))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WishlistItem>()), 0)
        XCTAssertTrue(OwnedLibrary(context: context).owned.covers(card("lugia")), "owned, without a page")
    }

    func testRemovingAStandaloneCardDoesntOwnIt() throws {
        let actions = WishlistActions(context: context)
        actions.add(card("lugia", "Lugia"))
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<WishlistItem>()).first)
        actions.remove(WishlistEntry(source: .standalone(itemID: item.id), card: card("lugia"), pageTitle: nil,
                                     binderTitle: nil, addedAt: .now))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WishlistItem>()), 0)
        XCTAssertFalse(OwnedLibrary(context: context).owned.covers(card("lugia")))
    }

    func testCompleteSetPagesInSetOrderAllWanted() throws {
        let set = CardSetSummary(id: "neo3", name: "Neo Revelation", language: .ja)
        let cards = (1...11).reversed().map { card("c\($0)", number: "\($0)") }
        let binder = BinderStore(context: context).createCompleteSet(set, cards: cards, layout: .pocket9)

        XCTAssertEqual(binder.title, "Neo Revelation Master Set")
        XCTAssertEqual(binder.completeSetID, "neo3")
        XCTAssertEqual(binder.completeSetCardCount, 11)
        XCTAssertEqual(binder.languageFocusRaw, "ja")
        let pages = binder.orderedPages
        XCTAssertEqual(pages.map(\.title), ["#1–9", "#10–11"])
        XCTAssertEqual(pages[0].grid.cards.map(\.number), (1...9).map(String.init))
        XCTAssertEqual(binder.progress.wanted, 11)
        XCTAssertEqual(binder.progress.owned, 0)
    }

    func testCompleteSetPagesForCardsWithoutNumbersUseNames() throws {
        let set = CardSetSummary(id: "tcgplayer-23722", name: "Pokemon Jungle", language: .ja)
        let cards = ["Bellsprout", "Clefable", "Electrode"].map { card($0, $0, number: "") }
        let binder = BinderStore(context: context).createCompleteSet(set, cards: cards, layout: .pocket9)
        XCTAssertEqual(binder.orderedPages.map(\.title), ["Bellsprout–Electrode"])
        XCTAssertEqual(binder.orderedPages[0].grid.cards.map(\.name), ["Bellsprout", "Clefable", "Electrode"])
    }
}
