import Foundation
import SwiftData
import SwiftUI

/// Binder and page operations used by the views. Keeps ordering, copying and
/// deletion rules out of SwiftUI so they can be unit tested.
@MainActor
struct BinderStore {
    let context: ModelContext

    @discardableResult
    func createBinder(title: String, layout: PageLayout = .default) -> Binder {
        let existing = (try? context.fetch(FetchDescriptor<Binder>())) ?? []
        let binder = Binder(
            title: Self.cleanTitle(title, fallback: "Untitled binder"),
            defaultLayout: layout,
            sortOrder: (existing.map(\.sortOrder).max() ?? -1) + 1
        )
        context.insert(binder)
        return binder
    }

    func rename(_ binder: Binder, to title: String) {
        binder.title = Self.cleanTitle(title, fallback: binder.title)
        binder.updatedAt = .now
    }

    /// Deletes a binder and, by cascade, all its pages. Callers must confirm first.
    func delete(_ binder: Binder) {
        context.delete(binder)
    }

    @discardableResult
    func addPage(to binder: Binder, title: String? = nil, layout: PageLayout? = nil) -> Page {
        let order = (binder.pages.map(\.sortOrder).max() ?? -1) + 1
        let page = Page(
            title: Self.cleanTitle(title ?? "", fallback: "Page \(binder.pages.count + 1)"),
            layout: layout ?? binder.defaultLayout,
            sortOrder: order
        )
        context.insert(page)
        page.binder = binder
        binder.updatedAt = .now
        return page
    }

    /// Duplicates a page right after the original, with the same cards and states.
    @discardableResult
    func duplicate(_ page: Page) -> Page? {
        guard let binder = page.binder else { return nil }
        for other in binder.pages where other.sortOrder > page.sortOrder {
            other.sortOrder += 1
        }
        let copy = Page(title: "\(page.title) copy", layout: page.grid.layout, sortOrder: page.sortOrder + 1)
        copy.pageDescription = page.pageDescription
        copy.tags = page.tags
        copy.grid = page.grid.duplicated()
        context.insert(copy)
        copy.binder = binder
        return copy
    }

    func rename(_ page: Page, to title: String) {
        page.title = Self.cleanTitle(title, fallback: page.title)
        page.updatedAt = .now
    }

    func delete(_ page: Page) {
        page.binder?.updatedAt = .now
        context.delete(page)
    }

    /// Applies a List `.onMove` to an ordered array and rewrites sortOrder.
    static func reorder<Item>(_ items: [Item], from source: IndexSet, to destination: Int, setOrder: (Item, Int) -> Void) {
        var reordered = items
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, item) in reordered.enumerated() {
            setOrder(item, index)
        }
    }

    static func cleanTitle(_ title: String, fallback: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(80))
    }
}
