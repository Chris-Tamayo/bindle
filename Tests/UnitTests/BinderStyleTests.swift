import SwiftData
import XCTest
@testable import Bindle

/// PRD v1.4 M: binder cover colours and page backgrounds.
@MainActor
final class BinderStyleTests: XCTestCase {
    func testNewBinderHasNoCoverAndTheDefaultBackground() {
        let binder = Binder(title: "Pulls")
        XCTAssertNil(binder.cover)
        XCTAssertEqual(binder.pageBackground, .standard)
        XCTAssertNil(binder.pageBackgroundRaw, "the default isn't stored")
    }

    func testStyleRoundTripsAndUnknownValuesFallBack() {
        let binder = Binder(title: "Pulls")
        binder.cover = .forest
        binder.pageBackground = .black
        XCTAssertEqual(binder.coverColorRaw, "forest")
        XCTAssertEqual(binder.pageBackground, .black)
        binder.pageBackground = .standard
        XCTAssertNil(binder.pageBackgroundRaw)
        binder.coverColorRaw = "neon"
        binder.pageBackgroundRaw = "leather"
        XCTAssertNil(binder.cover, "only the curated palette")
        XCTAssertEqual(binder.pageBackground, .standard)
    }

    /// PRD: six muted cover colours at most, four neutral page backgrounds.
    func testPaletteStaysSmall() {
        XCTAssertLessThanOrEqual(BinderCover.allCases.count, 6)
        XCTAssertEqual(PageBackground.allCases.count, 4)
    }

    /// WCAG 1.4.11: a cover colour reads against the app background (3:1),
    /// light and dark; cream is light by design and is drawn with an outline.
    func testCoverColoursMeetNonTextContrast() {
        let back = BindleHex.background
        for cover in BinderCover.allCases where !cover.needsOutline {
            let light = RGB(hex: cover.hex.light).contrast(with: RGB(hex: back.light))
            let dark = RGB(hex: cover.hex.dark).contrast(with: RGB(hex: back.dark))
            XCTAssertGreaterThanOrEqual(light, 3, "\(cover) light")
            XCTAssertGreaterThanOrEqual(dark, 3, "\(cover) dark")
        }
        XCTAssertGreaterThanOrEqual(RGB(hex: BindleHex.fieldBorder.light).contrast(with: RGB(hex: BinderCover.cream.hex.light)), 1.5)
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
        let current = try ModelContainer(for: Binder.self, Page.self, SyncTombstone.self, WishlistItem.self,
                                         configurations: ModelConfiguration(url: url))
        let binders = try current.mainContext.fetch(FetchDescriptor<Binder>())
        XCTAssertEqual(binders.map(\.title), ["Pulls"])
        XCTAssertNil(binders.first?.cover)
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
