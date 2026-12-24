import Foundation
import SwiftData

/// A folder of binders on the Collection tab (PRD v1.4 K6), to keep a long list
/// tidy. Device-only for now: folders aren't synced, and a binder's place in
/// one doesn't change the binder itself.
@Model
final class BinderFolder {
    @Attribute(.unique) var id: UUID
    var name: String
    var sortOrder: Int
    var createdAt: Date
    /// Shown as just its header on the Collection tab.
    var isCollapsed: Bool = false

    @Relationship(deleteRule: .nullify, inverse: \Binder.folder)
    var binders: [Binder] = []

    init(name: String, sortOrder: Int = 0, now: Date = .now) {
        id = UUID()
        self.name = name
        self.sortOrder = sortOrder
        createdAt = now
    }
}

/// How the Collection tab lays out folders and the binders outside them.
enum BinderFolderLayout {
    struct Folder: Equatable {
        let id: UUID
        let binderIDs: [UUID]
    }

    /// Folders in their order, each with its binders in the order given, then
    /// the binders in no folder. While searching, a folder with no matches is
    /// left out.
    static func layout(
        folderIDs: [UUID], binders: [(id: UUID, folderID: UUID?)], isSearching: Bool
    ) -> (folders: [Folder], loose: [UUID]) {
        let known = Set(folderIDs)
        let folders = folderIDs.map { folderID in
            Folder(id: folderID, binderIDs: binders.filter { $0.folderID == folderID }.map(\.id))
        }
        let loose = binders.filter { $0.folderID.map { !known.contains($0) } ?? true }.map(\.id)
        return (isSearching ? folders.filter { !$0.binderIDs.isEmpty } : folders, loose)
    }

    /// "3 binders"
    static func countLabel(_ count: Int) -> String { "\(count) binder\(count == 1 ? "" : "s")" }
}

extension BinderStore {
    private func folders() -> [BinderFolder] {
        (try? context.fetch(FetchDescriptor<BinderFolder>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
    }

    /// A new folder at the end of the list.
    @discardableResult
    func createFolder(named name: String) -> BinderFolder {
        let folder = BinderFolder(
            name: Self.cleanTitle(name, fallback: "New folder"),
            sortOrder: (folders().map(\.sortOrder).max() ?? -1) + 1
        )
        context.insert(folder)
        persist()
        return folder
    }

    func rename(_ folder: BinderFolder, to name: String) {
        folder.name = Self.cleanTitle(name, fallback: folder.name)
        persist()
    }

    /// Deletes the folder and keeps its binders, outside any folder.
    func delete(_ folder: BinderFolder) {
        for binder in folder.binders { binder.folder = nil }
        context.delete(folder)
        persist()
    }

    /// Puts a binder in a folder, or takes it out with nil.
    func move(_ binder: Binder, to folder: BinderFolder?) {
        guard binder.folder?.id != folder?.id else { return }
        binder.folder = folder
        persist()
    }

    func setCollapsed(_ folder: BinderFolder, _ isCollapsed: Bool) {
        folder.isCollapsed = isCollapsed
        persist()
    }
}
