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
}
