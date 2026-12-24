import SwiftData
import XCTest
@testable import Bindle

/// Which binders list under "Master sets" (owner, 2026-12-23).
@MainActor
final class BinderKindTests: XCTestCase {
    private var container: ModelContainer!
    private var store: BinderStore { BinderStore(context: container.mainContext) }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func masterSet() -> Binder {
        let cards = (1...10).map { CardRef(id: "c\($0)", name: "Card \($0)", setName: "Base Set", number: "\($0)", language: .en) }
        return store.createCompleteSet(CardSetSummary(id: "base1", name: "Base Set", language: .en), cards: cards)
    }

    func testMasterSetStaysOneWhenYouAddAPageOfYourOwn() {
        let binder = masterSet()
        XCTAssertTrue(binder.isMasterSetBinder)
        store.addPage(to: binder)
        XCTAssertTrue(binder.isMasterSetBinder)
    }

    func testABinderFromAnotherDeviceIsSortedByItsPages() {
        let binder = masterSet()
        // The set's details don't sync; the page mark does.
        binder.completeSetID = nil
        XCTAssertTrue(binder.isMasterSetBinder)
    }

    func testYourOwnBinderStaysYoursWithASetAddedAfterItsPages() {
        let binder = store.createBinder(title: "Favorites", layout: .pocket9)
        XCTAssertFalse(binder.isMasterSetBinder, "an empty binder is your own")
        store.addPage(to: binder)
        let setPage = store.addPage(to: binder)
        setPage.isSetPage = true
        XCTAssertFalse(binder.isMasterSetBinder)
    }

    // MARK: A master set's card bank

    private func card(_ set: String, _ language: CardLanguage = .en) -> CardRef {
        CardRef(id: "x", name: "Eevee", setName: set, number: "51", language: language)
    }

    func testAMasterSetsBankTakesOnlyItsSet() throws {
        let binder = masterSet()
        let scope = try XCTUnwrap(binder.bankScope)
        XCTAssertTrue(scope.contains(card("Base Set")))
        XCTAssertFalse(scope.contains(card("Jungle")))
        XCTAssertFalse(scope.contains(card("Base Set", .ja)))
        XCTAssertEqual(scope.label, "Base Set (EN)")

        binder.completeSetID = nil
        XCTAssertEqual(binder.bankScope?.name, "Base Set", "from another device, its cards say which set")
        store.addPage(to: binder)
        XCTAssertNil(binder.bankScope, "a page of your own shares the bank")
        XCTAssertNil(store.createBinder(title: "Favorites").bankScope)
    }

    func testACustomSetsBankTakesItsPokemon() throws {
        let binder = store.createCustomSet(CustomMasterSet(pokemon: "Eevee"), cards: [card("Jungle")])
        let scope = try XCTUnwrap(binder.bankScope)
        XCTAssertTrue(scope.contains(card("Any set")))
        XCTAssertFalse(scope.contains(CardRef(id: "y", name: "Mew", setName: "Jungle", number: "1", language: .en)))
    }

    func testSearchForABankFindsOnlyTheSet() async throws {
        let all = FixtureCardCatalog.shared.cards
        let name = try XCTUnwrap(all.first { $0.language == .en }).setName
        let model = CardSearchModel(catalog: FixtureCardCatalog.shared, debounce: .zero,
                                    scope: .init(name: name, language: .en, tier: .standard))
        await model.loadScope()
        await model.run(debounced: false)
        XCTAssertEqual(Set(model.loadedCards.map(\.id)), Set(all.filter { $0.setName == name && $0.language == .en }.map(\.id)))
        XCTAssertFalse(model.hasActiveFilters, "the set can't be cleared")
        model.query = "zzz"
        XCTAssertEqual(model.clearTitle, "Clear search")
        model.clearFilters()
        XCTAssertTrue(model.query.isEmpty)
        XCTAssertNotNil(model.selectedSet)

        let pikachu = CardSearchModel(catalog: FixtureCardCatalog.shared, debounce: .zero,
                                      scope: .init(name: "Every Pikachu", language: .en, tier: .standard, species: ["Pikachu"]))
        await pikachu.run(debounced: false)
        XCTAssertFalse(pikachu.loadedCards.isEmpty)
        XCTAssertTrue(pikachu.loadedCards.allSatisfy { $0.name.contains("Pikachu") })
    }

    func testSearchInACustomSetsBankMatchesWhatIsTyped() async {
        func card(_ id: String, _ name: String, set: String) -> CardRef {
            CardRef(id: id, name: name, setName: set, number: "1", language: .en)
        }
        let many = (0..<150).map { card("p\($0)", "Pikachu", set: "Jungle") }
        let catalog = FixtureCardCatalog(cards: many + [card("ex", "Pikachu ex", set: "151"), card("s", "Snorlax", set: "Jungle")])
        let model = CardSearchModel(catalog: catalog, debounce: .zero,
                                    scope: .init(name: "Every Pikachu", language: .en, tier: .standard, species: ["Pikachu"]))
        await model.run(debounced: false)
        XCTAssertEqual(model.loadedCards.count, 151, "all of its cards, past the first page")
        for (query, count) in [("Snorlax", 0), ("151", 1), ("jungle", 150), ("pikahcu", 151)] {
            model.query = query
            await model.run(debounced: false)
            XCTAssertEqual(model.loadedCards.count, count, query)
        }
    }
}
