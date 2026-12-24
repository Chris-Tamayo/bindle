import XCTest
@testable import Bindle

/// Finding a page's pockets from the cards seen on it.
final class PocketLatticeTests: XCTestCase {
    private let photo = CGSize(width: 1500, height: 2000)
    private let card = CGSize(width: 340, height: 475)

    /// The card in a pocket of a page that fills only the middle of the photo,
    /// with browser tabs above it and a Dock below, as Chris's first try did.
    private func rect(_ index: Int, columns: Int = 3, tilt: Double = 0) -> CGRect {
        let x = Double(index % columns - 1) * 365, y = Double(index / columns - 1) * 498
        let middle = CGPoint(x: 740 + x * cos(tilt) - y * sin(tilt), y: 950 + x * sin(tilt) + y * cos(tilt))
        return CGRect(x: middle.x - card.width / 2, y: middle.y - card.height / 2, width: card.width, height: card.height)
    }

    private func assertFinds(_ rects: [CGRect], tilt: Double = 0, _ message: String, line: UInt = #line) {
        guard let lattice = PocketLattice.fit(rects, in: photo, layout: .pocket9) else { return XCTFail(message, line: line) }
        for index in 0..<9 {
            let expected = rect(index, tilt: tilt), found = lattice.center(of: index)
            XCTAssertLessThan(hypot(found.x - expected.midX, found.y - expected.midY), 30, "\(message), pocket \(index)", line: line)
        }
    }

    func testBackgroundAroundThePageIsLeftOut() {
        assertFinds((0..<9).map { rect($0) }, "every card found")
        assertFinds([0, 2, 4, 7].map { rect($0) }, "four cards give away the other five")
        assertFinds([4, 6].map { rect($0) }, "two cards corner to corner")
    }

    func testThingsThatArentCardsAreIgnored() {
        let artBox = rect(4).insetBy(dx: 60, dy: 90)
        let sideBySide = rect(3).union(rect(4))
        let dockIcon = CGRect(x: 200, y: 1800, width: 90, height: 120)
        assertFinds([artBox, sideBySide, dockIcon] + [0, 4, 5, 6].map { rect($0) }, "junk")
    }

    func testATiltedPage() {
        assertFinds([0, 1, 4, 5, 8].map { rect($0, tilt: 0.05) }, tilt: 0.05, "three degrees")
    }

    func testTheSameCardsFoundAtSeveralSizes() {
        // Every find is a little off, and one card was also found with its sleeve.
        let shaky = [0, 4, 5, 7].flatMap { index in
            [-6.0, 0, 7].map { rect(index).offsetBy(dx: $0, dy: -$0) }
        }
        let sleeve = rect(4).insetBy(dx: -22, dy: -26)
        XCTAssertEqual(PocketLattice.merged(shaky).count, 4)
        assertFinds(shaky + [sleeve], "several sizes")
    }

    func testTooFewCardsGiveNothing() {
        XCTAssertNil(PocketLattice.fit([rect(4)], in: photo, layout: .pocket9))
        XCTAssertNil(PocketLattice.fit([rect(3), rect(4)], in: photo, layout: .pocket9), "one row says nothing about the others")
        XCTAssertNil(PocketLattice.fit([], in: photo, layout: .pocket9))
    }

    func testOnlyTheCardItselfFitsItsPocket() throws {
        let lattice = try XCTUnwrap(PocketLattice.fit((0..<9).map { rect($0) }, in: photo, layout: .pocket9))
        XCTAssertTrue(lattice.fits(rect(5), pocket: 5))
        XCTAssertFalse(lattice.fits(rect(5), pocket: 4))
        XCTAssertFalse(lattice.fits(rect(5).insetBy(dx: 40, dy: 60), pocket: 5))
        XCTAssertEqual(lattice.corners(of: 0)[0].x, rect(0).minX, accuracy: 8)
        XCTAssertEqual(lattice.corners(of: 0)[2].y, rect(0).maxY, accuracy: 10)
    }
}

/// Matching when the photo is too small for the collector number, as on
/// Chris's first page scan (Blastoise ex came out as older Blastoises).
final class PictureMatchTests: XCTestCase {
    private func card(_ id: String, _ name: String, _ number: String) -> CardRef {
        CardRef(id: id, name: name, setName: "Set \(id)", number: number, language: .en)
    }

    private var blastoises: [CardRef] {
        [card("base", "Blastoise", "2"), card("151", "Blastoise ex", "200"), card("go", "Blastoise", "017")]
    }

    func testThePictureMakesUpForAMissedEnding() {
        let reading = ScanReading(name: "Blastoise")
        let ranked = ScanMatcher.rank(blastoises, for: reading, imageDistances: ["base": 0.85, "151": 0.4, "go": 0.9])
        XCTAssertEqual(ranked.first?.card.id, "151")
        XCTAssertTrue(ScanMatcher.isConfident(ranked, for: reading))
        XCTAssertTrue(ScanVersions.unsure(in: ranked, for: reading).isEmpty)
    }

    func testPicturesThatDontSettleItAsk() {
        let reading = ScanReading(name: "Blastoise")
        let far = ScanMatcher.rank(blastoises, for: reading, imageDistances: ["base": 0.9, "151": 0.8, "go": 1])
        XCTAssertFalse(ScanMatcher.isConfident(far, for: reading), "no picture is close")
        XCTAssertFalse(ScanMatcher.isConfident(ScanMatcher.rank(blastoises, for: reading), for: reading), "no pictures")
    }

    func testAFarPictureOutweighsAFittingNumber() {
        // Litwick with its number misread as 2/12, a number another Litwick has.
        let reading = ScanReading(name: "Blastoise", number: "2")
        XCTAssertFalse(ScanMatcher.isConfident(ScanMatcher.rank(blastoises, for: reading, imageDistances: ["base": 0.95]), for: reading))
        XCTAssertTrue(ScanMatcher.isConfident(ScanMatcher.rank(blastoises, for: reading, imageDistances: ["base": 0.7]), for: reading))
    }

    func testAnotherVersionWithACloserPictureAsks() {
        // Lumineon V 156 read as 155, which is a Lumineon V too.
        let reading = ScanReading(name: "Blastoise ex", number: "184")
        let cards = [card("184", "Blastoise ex", "184"), card("200", "Blastoise ex", "200")]
        let ranked = ScanMatcher.rank(cards, for: reading, imageDistances: ["184": 0.71, "200": 0.43])
        XCTAssertFalse(ScanMatcher.isConfident(ranked, for: reading))
    }

    func testABroaderSearchFollowsUnlessTheCardWasFound() {
        let reading = ScanReading(name: "Blastoise ex", number: "200")
        XCTAssertEqual(ScanMatcher.requests(for: reading).map(\.query), ["blastoise ex 200", "blastoise ex", "blastoise"])
        XCTAssertTrue(ScanMatcher.isSettled(blastoises, for: reading))
        XCTAssertFalse(ScanMatcher.isSettled([blastoises[0]], for: reading))
    }

    func testEndingsRunIntoTheNameAreSplitOff() {
        for (read, name) in ["VaporeonV": "Vaporeon V", "Lumineon V": "Lumineon V", "MewtwoVSTAR": "Mewtwo VSTAR",
                             "Blastoise CX": "Blastoise ex", "Blastoise ex": "Blastoise ex", "Veluza": "Veluza"] {
            XCTAssertEqual(ScanTextParser.cleanName(read), name)
        }
    }
}
