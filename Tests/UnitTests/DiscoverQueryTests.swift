import XCTest
@testable import Bindle

final class DiscoverQueryTests: XCTestCase {
    func testPlainNameSearchesPagesAndCreator() {
        let query = DiscoverQuery("  Entei ")
        XCTAssertEqual(query.species, "Entei")
        XCTAssertEqual(query.creatorUsername, "entei")
    }

    func testAtPrefixSearchesOnlyCreator() {
        let query = DiscoverQuery("@Ash_Ketchum")
        XCTAssertEqual(query.species, "")
        XCTAssertEqual(query.creatorUsername, "ash_ketchum")
    }

    func testUsernamesWithPeriodsAreLookedUp() {
        XCTAssertEqual(DiscoverQuery("@Ash.Ketchum").creatorUsername, "ash.ketchum")
        XCTAssertEqual(DiscoverQuery("ash.k").creatorUsername, "ash.k")
        XCTAssertNil(DiscoverQuery("@ash.").creatorUsername)
    }

    func testNamesThatCannotBeUsernamesSkipCreatorLookup() {
        XCTAssertNil(DiscoverQuery("Mr. Mime").creatorUsername)
        XCTAssertNil(DiscoverQuery("ab").creatorUsername)
        XCTAssertNil(DiscoverQuery("リザードン").creatorUsername)
        XCTAssertEqual(DiscoverQuery("リザードン").species, "リザードン")
        XCTAssertNil(DiscoverQuery("").creatorUsername)
    }
}
