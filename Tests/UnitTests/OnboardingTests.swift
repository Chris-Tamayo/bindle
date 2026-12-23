import XCTest
@testable import Bindle

final class OnboardingTests: XCTestCase {
    func testTourEndsOnSignInForGuests() {
        XCTAssertEqual(WelcomeStep.design.next(isSignedIn: false), .masterSets)
        XCTAssertEqual(WelcomeStep.discover.next(isSignedIn: false), .signIn)
        XCTAssertNil(WelcomeStep.signIn.next(isSignedIn: false))
        XCTAssertEqual(WelcomeStep.afterSkip(isSignedIn: false), .signIn)
        XCTAssertNil(WelcomeStep.design.previous)
    }

    func testTourNeverAsksASignedInPersonToSignIn() {
        XCTAssertNil(WelcomeStep.discover.next(isSignedIn: true))
        XCTAssertNil(WelcomeStep.afterSkip(isSignedIn: true))
        XCTAssertFalse(WelcomeStep.shown(isSignedIn: true).contains(.signIn))
    }

    func testTourSamplesFillTheirPages() {
        XCTAssertEqual(WelcomeTourSample.underTheSea.count, 9)
        XCTAssertEqual(WelcomeTourSample.masterSet.progress.pageLabel, "8 of 12 owned")
        XCTAssertEqual(WelcomeTourSample.masterSet.cards.first?.name, "Bulbasaur")
        for page in WelcomeTourSample.publicPages {
            XCTAssertEqual(page.grid.cards.count, page.grid.layout.capacity, page.title)
            XCTAssertTrue(page.grid.cards.allSatisfy { $0.thumbnailURL != nil }, page.title)
        }
    }

    func testTourArtFitsItsSpace() {
        for size in [CGSize(width: 327, height: 300), CGSize(width: 354, height: 420)] {
            let gap: CGFloat = 8
            let width = WelcomeTourLayout.cardWidth(in: size, columns: 4, rows: 3, gap: gap)
            XCTAssertGreaterThan(width, 0)
            XCTAssertLessThanOrEqual(width * 4 + gap * 3, size.width + 0.01)
            XCTAssertLessThanOrEqual(width / CardThumbnail.aspectRatio * 3 + gap * 2, size.height + 0.01)
        }
        XCTAssertEqual(WelcomeTourLayout.cardWidth(in: .zero, columns: 3, rows: 3, gap: 8), 0)
    }

    func testBrandName() {
        XCTAssertEqual(AppBrand.pro, "MyBinder Pro")
    }
}
