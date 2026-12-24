@testable import Bindle
import XCTest

/// Pages with a card and a creator's pages keep loading as you scroll.
@MainActor
final class PageBatchesTests: XCTestCase {
    func testPagesWithACardLoadToTheEnd() async throws {
        let model = PageSearchModel(discovery: try discovery(count: 45))
        model.species = "Entei"
        await model.run(debounce: .zero)
        XCTAssertEqual(loaded(model).count, 20)
        await model.loadMoreIfNeeded(current: loaded(model)[0])
        XCTAssertEqual(loaded(model).count, 20, "only near the end")
        await model.loadMoreIfNeeded(current: loaded(model)[19])
        await model.loadMoreIfNeeded(current: loaded(model)[39])
        XCTAssertEqual(Set(loaded(model).map(\.id)).count, 45)

        await model.run(debounce: .zero)
        XCTAssertEqual(loaded(model).count, 45, "coming back keeps the pages")
        model.exactCardID = "none"
        await model.run(debounce: .zero)
        XCTAssertEqual(model.phase, .loaded([]), "a new search starts over")
    }

    func testACreatorsPagesLoadToTheEnd() async throws {
        let discovery = try discovery(count: 65)
        let model = CreatorPagesModel(discovery: discovery, creator: FixtureDiscoveryService.seedCreator)
        try await model.start()
        XCTAssertEqual(model.list.pages.count, 30)
        await model.loadMoreIfNeeded(current: model.list.pages[29])
        await model.loadMoreIfNeeded(current: model.list.pages[59])
        XCTAssertEqual(model.list.pages, discovery.pages)
        XCTAssertTrue(model.list.reachedEnd)
    }

    func testABatchOfRepeatsLoadsTheNextOne() async throws {
        let pages = try discovery(count: 5).pages
        var list = PageBatches()
        list.add(Array(pages[0..<2]), limit: 2)
        let batches = [2: Array(pages[0..<2]), 4: Array(pages[2..<4])]
        let more = await list.loadingMore(limit: 2) { batches[$0] ?? [] }
        XCTAssertEqual(more.pages, Array(pages[0..<4]))
        XCTAssertEqual(more.offset, 6)
    }

    private func loaded(_ model: PageSearchModel) -> [PublicPage] {
        if case .loaded(let pages) = model.phase { pages } else { [] }
    }

    /// `count` pages that all have Entei, by one creator.
    private func discovery(count: Int) throws -> FixtureDiscoveryService {
        let entei = try XCTUnwrap(FixtureCardCatalog.shared.cards.first { $0.name == "Entei" })
        var grid = PageGrid(layout: .pocket9)
        grid.setCard(entei, at: 0, state: .owned)
        return FixtureDiscoveryService(pages: (0..<count).map { index in
            PublicPage(
                id: UUID(), creatorId: FixtureDiscoveryService.seedCreator, creatorUsername: "ash", title: "Page \(index)",
                tags: [], layout: "pocket9", publishedAt: nil, saveCount: 0, likeCount: 0, isSeed: false,
                sourceCreatorUsername: nil, filled: 1, owned: 1, languages: ["en"], capacity: 9, grid: grid
            )
        })
    }
}
