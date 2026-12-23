import SwiftData
import XCTest
@testable import Bindle

/// PRD v1.4 M: binder page backgrounds.
@MainActor
final class BinderStyleTests: XCTestCase {
    func testNewBinderStartsBlack() {
        let binder = Binder(title: "Pulls")
        XCTAssertEqual(binder.pageBackground, .black)
    }

    func testStyleRoundTripsAndUnknownValuesFallBack() {
        let binder = Binder(title: "Pulls")
        binder.pageBackground = .white
        XCTAssertEqual(binder.pageBackground, .white)
        binder.pageBackground = .standard
        XCTAssertNil(binder.pageBackgroundRaw)
        binder.pageBackgroundRaw = "leather"
        XCTAssertEqual(binder.pageBackground, .standard)
        binder.pageBackgroundRaw = "nearBlack"
        XCTAssertEqual(binder.pageBackground, .black, "near black was removed")
    }

    /// PRD: neutral page backgrounds.
    func testPaletteStaysSmall() {
        XCTAssertEqual(PageBackground.allCases, [.black, .white, .standard])
    }

    /// On a fixed background, pockets use that background's appearance, so
    /// text keeps 4.5:1 and outlines 3:1 there too.
    func testTokensKeepContrastOnEveryPageBackground() throws {
        for background in PageBackground.allCases where background != .standard {
            let page = RGB(hex: try XCTUnwrap(background.hex))
            let dark = background.colorScheme == .dark
            for text in [BindleHex.ink, BindleHex.secondaryInk] {
                let ratio = RGB(hex: dark ? text.dark : text.light).contrast(with: page)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(background) text")
            }
            let border = RGB(hex: dark ? BindleHex.fieldBorder.dark : BindleHex.fieldBorder.light)
            XCTAssertGreaterThanOrEqual(border.contrast(with: page), 3, "\(background) outlines")
        }
        XCTAssertNil(PageBackground.standard.colorScheme, "the default follows the app")
    }

    /// A store made before binder style (the binder as it was, below) opens
    /// with the current models: the binder is kept and its style is the default.
    func testAnOlderStoreOpensWithDefaultStyles() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("binder-style-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try ModelContainer(for: Schema([BeforeBinderStyle.Binder.self]), configurations: ModelConfiguration(url: url))
            old.mainContext.insert(BeforeBinderStyle.Binder(title: "Pulls"))
            try old.mainContext.save()
        }
        let current = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self, WishlistItem.self,
                                         configurations: ModelConfiguration(url: url))
        let binders = try current.mainContext.fetch(FetchDescriptor<Binder>())
        XCTAssertEqual(binders.map(\.title), ["Pulls"])
        XCTAssertEqual(binders.first?.pageBackground, .standard)
    }
}

/// The binder model before cover colours and page backgrounds.
enum BeforeBinderStyle {
    @Model
    final class Binder {
        @Attribute(.unique) var id: UUID
        var title: String
        var binderDescription = ""
        var defaultLayoutRaw = PageLayout.default.rawValue
        var languageFocusRaw = CardLanguage.en.rawValue
        var sortOrder = 0
        var createdAt = Date.now
        var updatedAt = Date.now
        var archivedAt: Date?
        var needsSync = true
        var completeSetID: String?
        var completeSetCardCount: Int?
        var completeSetName: String?
        var completeSetTierRaw: String?

        init(title: String) {
            id = UUID()
            self.title = title
        }
    }
}
