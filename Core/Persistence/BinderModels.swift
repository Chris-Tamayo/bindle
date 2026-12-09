import Foundation
import SwiftData

/// A user's binder. Local-first: lives in SwiftData on device; cloud sync
/// arrives in Phase 3.
@Model
final class Binder {
    @Attribute(.unique) var id: UUID
    var title: String
    var binderDescription: String
    var defaultLayoutRaw: String
    var languageFocusRaw: String
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
    var archivedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \Page.binder)
    var pages: [Page] = []

    init(
        title: String,
        description: String = "",
        defaultLayout: PageLayout = .default,
        languageFocus: CardLanguage = .en,
        sortOrder: Int = 0,
        now: Date = .now
    ) {
        id = UUID()
        self.title = title
        binderDescription = description
        defaultLayoutRaw = defaultLayout.rawValue
        languageFocusRaw = languageFocus.rawValue
        self.sortOrder = sortOrder
        createdAt = now
        updatedAt = now
    }

    var defaultLayout: PageLayout {
        get { PageLayout(rawValue: defaultLayoutRaw) ?? .default }
        set { defaultLayoutRaw = newValue.rawValue }
    }

    var orderedPages: [Page] {
        pages.sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    /// Owned / filled across every page, for the binder list.
    var progress: PageProgress {
        let all = pages.map(\.grid.progress)
        return PageProgress(
            owned: all.map(\.owned).reduce(0, +),
            wanted: all.map(\.wanted).reduce(0, +),
            capacity: all.map(\.capacity).reduce(0, +)
        )
    }
}

/// One binder page. The grid is stored as a Codable value so layout and slot
/// rules stay in the pure, unit-tested `PageGrid`.
@Model
final class Page {
    @Attribute(.unique) var id: UUID
    var title: String
    var pageDescription: String
    var tags: [String]
    /// Local pages are private until published (Phase 4).
    var isPublic: Bool
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
    var gridData: Data
    var binder: Binder?

    init(title: String, layout: PageLayout = .default, sortOrder: Int = 0, now: Date = .now) {
        id = UUID()
        self.title = title
        pageDescription = ""
        tags = []
        isPublic = false
        self.sortOrder = sortOrder
        createdAt = now
        updatedAt = now
        gridData = Self.encode(PageGrid(layout: layout))
    }

    /// The page's grid. Setting it saves and bumps `updatedAt`.
    var grid: PageGrid {
        get { (try? JSONDecoder().decode(PageGrid.self, from: gridData)) ?? PageGrid() }
        set {
            gridData = Self.encode(newValue)
            updatedAt = .now
        }
    }

    private static func encode(_ grid: PageGrid) -> Data {
        (try? JSONEncoder().encode(grid)) ?? Data()
    }
}
