import Foundation

/// Wire format for `sync_binder` and `my_changes().binders`.
struct BinderPayload: Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var description: String
    var defaultLayout: String
    var languageFocus: String
    var sortOrder: Int
    var archivedAt: Date?
    var updatedAt: Date
    var deletedAt: Date?
}

/// Wire format for `sync_page` and `my_changes().pages`. The grid encodes as
/// `{ layout, slots: [ { card, state } ] }`, which the server stores as slots.
struct PagePayload: Codable, Equatable, Sendable {
    let id: UUID
    /// Nil for a page outside a binder.
    var binderId: UUID?
    var title: String
    var description: String
    var tags: [String]
    var sortOrder: Int
    var updatedAt: Date
    var deletedAt: Date?
    /// Attribution, set by the server when the page is a saved copy. The
    /// server ignores these on upload; only `save_page` sets them.
    var sourcePageId: UUID?
    var sourceCreatorUsername: String?
    var grid: PageGrid
    /// Part of a master set. Nil from a server that doesn't keep it yet.
    var isSetPage: Bool?
}

struct ChangeSet: Decodable, Equatable, Sendable {
    var binders: [BinderPayload]
    var pages: [PagePayload]
    /// Every page of theirs that is public, not only changed ones. Nil from a
    /// server that doesn't send it yet.
    var publicPages: [UUID]?
    var serverTime: Date
}

enum SyncWriteResult: String, Sendable {
    /// The server took the write.
    case saved
    /// The server already has a newer version; the next pull brings it down.
    case stale
}

/// The server side of sync, as a protocol so the engine is testable.
protocol SyncRemote: Sendable {
    func push(_ binder: BinderPayload) async throws -> SyncWriteResult
    func push(_ page: PagePayload) async throws -> SyncWriteResult
    func delete(kind: SyncTombstone.Kind, id: UUID, at date: Date) async throws
    func changes(since: Date?) async throws -> ChangeSet
    func push(_ bank: BankUpload) async throws -> BankWriteResult
    /// Nil from a server that doesn't keep card banks yet.
    func bankChanges(since: Date?) async throws -> BankChanges?
    /// False when the server didn't take them.
    func push(_ cards: OwnedUpload) async throws -> Bool
    /// Nil from a server that doesn't keep owned cards yet.
    func ownedChanges(since: Date?) async throws -> OwnedChanges?
    /// False when the server didn't take them.
    func push(_ cards: WishlistUpload) async throws -> Bool
    /// Nil from a server that doesn't keep wishlist cards yet.
    func wishlistChanges(since: Date?) async throws -> WishlistChanges?
}

extension Binder {
    var payload: BinderPayload {
        BinderPayload(
            id: id, title: title, description: binderDescription, defaultLayout: defaultLayoutRaw,
            languageFocus: languageFocusRaw, sortOrder: sortOrder, archivedAt: archivedAt, updatedAt: updatedAt
        )
    }

    func apply(_ remote: BinderPayload) {
        title = remote.title
        binderDescription = remote.description
        defaultLayoutRaw = remote.defaultLayout
        languageFocusRaw = remote.languageFocus
        sortOrder = remote.sortOrder
        archivedAt = remote.archivedAt
        updatedAt = remote.updatedAt
        needsSync = false
    }
}

extension Page {
    var payload: PagePayload {
        PagePayload(
            id: id, binderId: binder?.id, title: title, description: pageDescription, tags: tags,
            sortOrder: sortOrder, updatedAt: updatedAt, grid: grid, isSetPage: isSetPage
        )
    }

    func apply(_ remote: PagePayload, binder: Binder?) {
        title = remote.title
        pageDescription = remote.description
        tags = remote.tags
        sortOrder = remote.sortOrder
        gridData = (try? JSONEncoder().encode(remote.grid)) ?? gridData
        self.binder = binder
        if let source = remote.sourcePageId { sourcePageID = source }
        if let creator = remote.sourceCreatorUsername { sourceCreatorUsername = creator }
        if let remote = remote.isSetPage { isSetPage = remote }
        updatedAt = remote.updatedAt
        needsSync = false
    }
}
