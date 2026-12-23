import SwiftData
import XCTest
@testable import Bindle

final class FeedInterestsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "FeedInterestsTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func card(_ name: String) -> CardRef {
        CardRef(id: name.lowercased(), name: name, setName: "Neo Revelation", number: "1", language: .en)
    }

    func testPriorityOrderAndDuplicatesIgnoringCaseAndAccents() {
        let names = FeedInterests.names(
            wishlist: ["Lugia", "Entei"],
            liked: ["entei", "Suicune"],
            viewed: ["Pokémon Center", "pokemon center", " "],
            binders: ["Raikou", "LUGIA"],
            onboarding: ["Vintage", "Eeveelutions"]
        )
        XCTAssertEqual(Array(names.prefix(5)), ["Lugia", "Entei", "Suicune", "Pokémon Center", "Raikou"])
        XCTAssertEqual(names.count, 5 + FeedInterests.starterSpecies["Eeveelutions"]!.count, "Vintage names no Pokémon")
        XCTAssertEqual(names.last, "Sylveon")
    }

    func testCappedAtTheLimitKeepingTheMostTelling() {
        let many = (0..<400).map { "Card \($0)" }
        let names = FeedInterests.names(wishlist: ["Wanted"], liked: [], viewed: [], binders: many, onboarding: [])
        XCTAssertEqual(names.count, FeedInterests.limit)
        XCTAssertEqual(names.first, "Wanted")
    }

    func testLogKeepsMostRecentFirstWithoutRepeatsAndResets() {
        let log = InterestLog(defaults: defaults)
        log.recordView(of: card("Entei"))
        log.recordView(of: card("Lugia"))
        log.recordView(of: card("Entei"))
        XCTAssertEqual(log.viewed, ["Entei", "Lugia"])
        log.recordLike(of: [card("Suicune"), card("Raikou"), card("Suicune")])
        XCTAssertEqual(log.liked, ["Suicune", "Raikou"])
        for index in 0..<60 { log.recordView(of: card("Card \(index)")) }
        XCTAssertEqual(log.viewed.count, InterestLog.cap)
        XCTAssertEqual(log.viewed.first, "Card 59")
        log.reset()
        XCTAssertTrue(log.viewed.isEmpty && log.liked.isEmpty)
    }

    func testClearingViewingHistoryKeepsLikes() {
        let log = InterestLog(defaults: defaults)
        log.recordView(of: card("Entei"))
        log.recordLike(of: [card("Suicune")])
        log.clearViewed()
        XCTAssertTrue(log.viewed.isEmpty)
        XCTAssertEqual(log.liked, ["Suicune"])
    }

    @MainActor
    func testCurrentReadsWishlistBindersLogAndOnboarding() throws {
        let container = try ModelContainer(
            for: Binder.self, Page.self, WishlistItem.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let store = BinderStore(context: context)
        let page = store.addPage(to: store.createBinder(title: "Beasts"))
        var grid = page.grid
        grid.setCard(card("Raikou"), at: 0, state: .owned)
        page.grid = grid
        context.insert(WishlistItem(card: card("Lugia")))
        let log = InterestLog(defaults: defaults)
        log.recordView(of: card("Celebi"))
        defaults.set("Starters", forKey: CollectingPreferences.interestsKey)

        let names = FeedInterests.current(context: context, log: log, defaults: defaults)

        XCTAssertEqual(Array(names.prefix(3)), ["Lugia", "Celebi", "Raikou"])
        XCTAssertTrue(names.contains("Charmander"), "onboarding's Starters pick")
    }

    @MainActor
    func testFeedSendsInterestsAndMarksPersonalPagesFirst() async {
        let discovery = RecordingDiscovery()
        let model = FeedModel(discovery: discovery, batch: 5) { ["Umbreon"] }
        await model.start()
        XCTAssertEqual(discovery.interests, [["Umbreon"]])
        XCTAssertEqual(model.pages.first?.title, "Eeveelutions")
        XCTAssertTrue(model.pages.first?.isPersonalized == true)
        XCTAssertEqual(model.pages.filter(\.isPersonalized).count, 1)
    }
}

/// Discovery double that records the interests sent with each feed request.
final class RecordingDiscovery: DiscoveryService, @unchecked Sendable {
    let base = FixtureDiscoveryService()
    var interests: [[String]] = []

    func feed(seen: [UUID], interests: [String], limit: Int) async throws -> [PublicPage] {
        self.interests.append(interests)
        return try await base.feed(seen: seen, interests: interests, limit: limit)
    }
    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] { [] }
    func creator(username: String) async throws -> CreatorProfile? { nil }
    func pages(byCreator id: UUID) async throws -> [PublicPage] { [] }
}
