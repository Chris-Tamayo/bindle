import SwiftData
import XCTest
@testable import Bindle

final class ShareURLTests: XCTestCase {
    func testWebLinkRoundTrips() throws {
        let url = ShareURL.web(token: "Ab12Cd34Ef56Gh78")
        XCTAssertEqual(url.absoluteString, "https://mybinder.tamago.studio/s/?t=Ab12Cd34Ef56Gh78")
        XCTAssertEqual(ShareURL.token(in: url), "Ab12Cd34Ef56Gh78")
    }

    func testAppSchemeLinkOpens() throws {
        XCTAssertEqual(ShareURL.token(in: try XCTUnwrap(URL(string: "mybinder://s?t=Ab12Cd34Ef56Gh78"))), "Ab12Cd34Ef56Gh78")
        XCTAssertEqual(ShareURL.token(in: try XCTUnwrap(URL(string: "mybinder:///s?t=Ab12Cd34Ef56Gh78"))), "Ab12Cd34Ef56Gh78")
    }

    func testOtherURLsAreIgnored() throws {
        let rejected = [
            "https://mybinder.tamago.studio/",
            "https://mybinder.tamago.studio/support/?t=Ab12Cd34Ef56Gh78",
            "https://example.com/s/?t=Ab12Cd34Ef56Gh78",
            "https://mybinder.tamago.studio/s/",
            "https://mybinder.tamago.studio/s/?t=short",
            "https://mybinder.tamago.studio/s/?t=Ab12Cd34-f56Gh78",
            "mybinder://other?t=Ab12Cd34Ef56Gh78",
        ]
        for string in rejected {
            XCTAssertNil(ShareURL.token(in: try XCTUnwrap(URL(string: string))), string)
        }
    }
}

final class SharedItemDecodingTests: XCTestCase {
    func testDecodesServerShape() throws {
        let json = """
        {"kind":"binder","token":"Ab12Cd34Ef56Gh78","id":"aaaaaaaa-0000-0000-0000-000000000001",
         "title":"Eeveelutions","description":"","ownerUsername":"ash",
         "pages":[{"id":"bbbbbbbb-0000-0000-0000-000000000001","title":"Page one","layout":"pocket4",
           "filled":2,"owned":1,"capacity":4,
           "grid":{"layout":"pocket4","slots":[
             {"card":{"id":"c1","name":"Eevee","setName":"S","number":"1","language":"en"},"state":"owned"},
             {"card":{"id":"c2","name":"Vaporeon","setName":"S","number":"2","language":"en"},"state":"wanted"},
             {"card":null,"state":"empty"},{"card":null,"state":"empty"}]}}]}
        """
        let item = try JSONDecoder().decode(SharedItem.self, from: Data(json.utf8))
        XCTAssertEqual(item.kind, .binder)
        XCTAssertEqual(item.ownerLabel, "@ash")
        XCTAssertEqual(item.summary, "1 page · 1 of 2 owned")
        XCTAssertEqual(item.pages[0].grid.layout, .pocket4)
        XCTAssertEqual(item.pages[0].grid.progress.owned, 1)
    }

    func testNullMeansTheLinkIsGone() throws {
        XCTAssertNil(try JSONDecoder().decode(SharedItem?.self, from: Data("null".utf8)))
    }
}

@MainActor
final class SharedCopierTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func sample(_ token: String) async throws -> SharedItem {
        let item = try await FixtureShareService().item(token: token)
        return try XCTUnwrap(item)
    }

    func testBinderCopyHasEveryPageWithCardsWantedAndCredit() async throws {
        let item = try await sample(FixtureShareService.binderToken)
        XCTAssertGreaterThan(item.pages.map(\.owned).reduce(0, +), 0, "fixture should have owned cards")

        let binder = SharedCopier(context: context).copyBinder(item, isOwn: false)

        XCTAssertEqual(binder.title, item.title)
        XCTAssertEqual(binder.orderedPages.map(\.title), item.pages.map(\.title))
        XCTAssertEqual(binder.orderedPages.map(\.grid.progress.owned), Array(repeating: 0, count: item.pages.count))
        XCTAssertEqual(binder.orderedPages.map(\.grid.progress.filled), item.pages.map(\.filled))
        XCTAssertTrue(binder.orderedPages.allSatisfy { $0.sourceCreatorUsername == "ash" && !$0.isPublic && $0.needsSync })
    }

    func testCardsYouOwnAreOwnedInTheCopy() async throws {
        let item = try await sample(FixtureShareService.pageToken)
        let store = BinderStore(context: context)
        let card = try XCTUnwrap(item.pages[0].grid.cards.first)
        let mine = store.createDraftPage()
        var grid = mine.grid
        grid.setCard(card, at: 0, state: .owned)
        mine.grid = grid

        let page = SharedCopier(context: context)
            .copy(item.pages[0], from: item, isOwn: false, into: store.createBinder(title: "Mine"))

        for slot in page.grid.slots where !slot.isEmpty {
            XCTAssertEqual(slot.state == .owned, slot.card?.printingKey == card.printingKey)
        }
    }

    func testOwnLinkCopiesWithoutCredit() async throws {
        let item = try await sample(FixtureShareService.pageToken)
        let binder = BinderStore(context: context).createBinder(title: "Mine")

        let page = SharedCopier(context: context).copy(item.pages[0], from: item, isOwn: true, into: binder)

        XCTAssertEqual(page.grid, item.pages[0].grid.savedCopy(), "what you own now decides the marks, not the link")
        XCTAssertNil(page.sourceCreatorUsername)
        XCTAssertEqual(page.binder, binder)
    }

    func testPageGoesAtTheEndOfTheBinder() async throws {
        let item = try await sample(FixtureShareService.pageToken)
        let store = BinderStore(context: context)
        let binder = store.createBinder(title: "Mine")
        store.addPage(to: binder)
        store.addPage(to: binder)

        let page = SharedCopier(context: context).copy(item.pages[0], from: item, isOwn: false, into: binder)

        XCTAssertEqual(binder.orderedPages.last, page)
        XCTAssertEqual(page.grid.progress.owned, 0)
    }
}
