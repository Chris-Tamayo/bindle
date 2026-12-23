import Foundation
import SwiftData

/// "Copy a page" on a blank page (Chris, 2026-12-23): the design fills the page
/// you just made instead of adding another one. In a binder, the page keeps the
/// binder's size and cards that don't fit go to the card bank.
extension PageSaver {
    /// One of your own pages: same cards and states, like Duplicate.
    func fill(_ page: Page, withCopyOf original: Page) {
        page.sourcePageID = original.sourcePageID
        page.sourceCreatorUsername = original.sourceCreatorUsername
        fill(page, title: original.title, tags: original.tags, grid: original.grid.duplicated())
    }

    /// A public page. Someone else's is copied by the server, which keeps the
    /// credit, counts the save and needs a binder: `binder` is where a page
    /// outside one goes. Returns nil for your own page, which isn't a save.
    @discardableResult
    func fill(
        _ page: Page, with source: PublicPage, isOwnPage: Bool, movingInto binder: Binder? = nil
    ) async throws -> SaveResult? {
        if isOwnPage {
            fill(page, title: source.title, tags: source.tags, grid: source.grid.marked(OwnedLibrary(context: context).owned))
            return nil
        }
        guard let target = page.binder ?? binder else {
            throw SupabaseError.message("Choose a binder for this page first.")
        }
        let copyID = UUID()
        let result = try await social.save(source.id, copyID: copyID, into: target.payload)

        let store = BinderStore(context: context)
        let keepsSize = !target.pages.isEmpty
        if page.binder == nil { store.move(page, to: target) }
        let size = page.grid.layout, order = page.sortOrder
        let ownTitle = page.hasDefaultTitle ? nil : page.title
        // The blank page becomes the server's copy; its old id is deleted there.
        context.insert(SyncTombstone(kind: .page, targetID: page.id))
        page.id = copyID
        page.apply(result.page, binder: target)
        page.sortOrder = order
        if let ownTitle { page.title = ownTitle }
        if keepsSize { page.resize(to: size) }
        page.touch()
        // Saving marks the cards you own; the server's copy starts all wanted.
        store.persist()
        return result
    }

    private func fill(_ page: Page, title: String, tags: [String], grid: PageGrid) {
        let size = page.binder == nil ? grid.layout : page.grid.layout
        if page.hasDefaultTitle { page.title = title }
        page.tags = tags
        page.grid = grid
        page.resize(to: size)
        BinderStore(context: context).persist()
    }
}

extension Page {
    /// Still "New page" or "Page 3", so a copied design may name it.
    var hasDefaultTitle: Bool {
        title.range(of: #"^(New page|Page \d+)$"#, options: .regularExpression) != nil
    }
}
