import Foundation
import Observation
import SwiftData

/// Two-way sync of binders and pages for a signed-in user (PRD: accounts and sync).
///
/// Rules:
/// - IDs are made on the device, so uploads only ever add or update the
///   user's own rows; a first sign-in never overwrites cloud data.
/// - Push first, then pull. Each side keeps the newer `updatedAt`.
/// - A local edit that hasn't been pushed is never overwritten by a pull.
/// - Deletes travel as tombstones.
/// - What you own comes first (`SyncEngine+Owned`), and pages' marks follow it.
/// - Then wishlist cards that aren't on a page (`SyncEngine+Wishlist`).
/// - Card banks follow, card by card (`SyncEngine+Banks`).
/// - Signing in turns sync on, unless this device's binders belong to another
///   account (`SyncEngine+Accounts`).
@MainActor
@Observable
final class SyncEngine {
    enum Status: Equatable {
        case idle
        case syncing
        case synced(Date)
        case failed(String)
    }

    private(set) var status: Status = .idle
    let defaults: UserDefaults
    /// Bumped when a setting in `defaults` changes, so views redraw.
    var settingsVersion = 0
    @ObservationIgnored private var running: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: Sync

    /// Runs one push + pull, unless sync is off for this user. Safe to call
    /// often: calls take turns, so when one returns, every edit made before it
    /// was called has had its chance to upload.
    func sync(user: UUID, remote: any SyncRemote, context: ModelContext) async {
        while let running { await running.value }
        // Its own task, so a screen closing doesn't cut a sync short.
        let task = Task { await run(user: user, remote: remote, context: context) }
        running = task
        await task.value
    }

    private func run(user: UUID, remote: any SyncRemote, context: ModelContext) async {
        defer { running = nil }
        do {
            guard isOn(for: user), try claimDevice(for: user, context: context) else { return }
            status = .syncing
            let catchingUp = needsCatchUp(for: user)
            if catchingUp {
                try prepareToCatchUp(with: try await remote.changes(since: nil), user: user, context: context)
            }
            let ownedProblem = try await syncOwnedOrProblem(user: user, remote: remote, context: context)
            let wishlistProblem = try await syncWishlistOrProblem(user: user, remote: remote, context: context)
            try await push(remote: remote, context: context) { [self] in isOn(for: user) }
            let bankProblem = try await pushBanksOrProblem(user: user, remote: remote, context: context)
            let publicBefore = try publicPageIDs(context)
            let changes = try await remote.changes(since: catchingUp ? nil : lastPull(for: user))
            guard isOn(for: user) else { throw CancellationError() }
            let replaced = try apply(changes, context: context)
            // One published or made private during the download is newer than the answer.
            let changedHere = try publicPageIDs(context).symmetricDifference(publicBefore)
            try applyPublicPages(changes, except: changedHere, context: context)
            try matchMarks(on: changes.pages, context: context)
            try context.save()
            finishedSync(at: changes.serverTime, for: user)
            try await pullBanks(user: user, remote: remote, context: context)
            try rescue(replaced, context: context)
            if let problem = ownedProblem ?? wishlistProblem ?? bankProblem { throw problem }
            status = .synced(.now)
        } catch SupabaseError.offline {
            status = .failed("You're offline. Changes are saved on this device and will sync later.")
        } catch SupabaseError.unreachable {
            status = .failed("Can't reach \(AppBrand.name) right now. Changes are saved on this device and will sync later.")
        } catch is CancellationError {
            // Turned off, or signed out, part way. What's left waits for next time.
            status = .idle
        } catch {
            status = .failed("Sync didn't finish. Try again in a moment.")
        }
    }

    func push(
        remote: any SyncRemote, context: ModelContext, while allowed: () -> Bool = { true }
    ) async throws {
        func check() throws { if !allowed() { throw CancellationError() } }
        for tombstone in try context.fetch(FetchDescriptor<SyncTombstone>()) {
            try check()
            try await remote.delete(kind: tombstone.kind, id: tombstone.targetID, at: tombstone.deletedAt)
            context.delete(tombstone)
        }
        let dirtyBinders = #Predicate<Binder> { $0.needsSync == true }
        let binders = try context.fetch(FetchDescriptor(predicate: dirtyBinders))
        for binder in binders where binder.stillExists {
            try check()
            let payload = binder.payload
            _ = try await remote.push(payload)
            // An edit made during the upload still has to go up.
            if binder.stillExists, binder.updatedAt == payload.updatedAt { binder.needsSync = false }
        }
        let dirtyPages = #Predicate<Page> { $0.needsSync == true }
        let pages = try context.fetch(FetchDescriptor(predicate: dirtyPages))
        for page in pages where page.stillExists {
            try check()
            let payload = page.payload, sent = page.gridData
            _ = try await remote.push(payload)
            // Marks can change without a new edit time.
            if page.stillExists, page.updatedAt == payload.updatedAt, page.gridData == sent { page.needsSync = false }
        }
    }

    /// Returns the owned bank cards that newer copies of pages took off them.
    @discardableResult
    func apply(_ changes: ChangeSet, context: ModelContext) throws -> [ReplacedCards] {
        var bindersByID = Dictionary(
            uniqueKeysWithValues: try context.fetch(FetchDescriptor<Binder>()).map { ($0.id, $0) }
        )
        let pagesByID = Dictionary(
            uniqueKeysWithValues: try context.fetch(FetchDescriptor<Page>()).map { ($0.id, $0) }
        )
        for remote in changes.binders {
            bindersByID[remote.id] = apply(remote, local: bindersByID[remote.id], context: context)
        }
        var replaced: [ReplacedCards] = []
        for remote in changes.pages {
            let page = pagesByID[remote.id]
            let cards = remote.deletedAt == nil ? page?.bankCardsReplaced(by: remote.grid) ?? [] : []
            apply(remote, local: page, binder: remote.binderId.flatMap { bindersByID[$0] }, context: context)
            if let page, !cards.isEmpty { replaced.append(ReplacedCards(page: page, cards: cards)) }
        }
        return replaced
    }

    /// Downloaded pages show what's owned here, and owned cards the list never
    /// heard of join it.
    private func matchMarks(on downloaded: [PagePayload], context: ModelContext) throws {
        let ids = Set(downloaded.map(\.id))
        let pages = try context.fetch(FetchDescriptor<Page>()).filter { ids.contains($0.id) }
        OwnedLibrary(context: context).reconcile(pages, learning: .found)
    }

    private func publicPageIDs(_ context: ModelContext) throws -> Set<UUID> {
        Set(try context.fetch(FetchDescriptor<Page>(predicate: #Predicate { $0.isPublic == true })).map(\.id))
    }

    /// The server decides what's public. This only shows it here; it isn't an edit.
    private func applyPublicPages(_ changes: ChangeSet, except changedHere: Set<UUID>, context: ModelContext) throws {
        guard let publicPages = changes.publicPages.map(Set.init) else { return }
        for page in try context.fetch(FetchDescriptor<Page>()) where !changedHere.contains(page.id) {
            let isPublic = publicPages.contains(page.id)
            if page.isPublic != isPublic { page.isPublic = isPublic }
        }
    }

    /// Applies one remote binder. Returns the local binder that now exists, if any.
    private func apply(_ remote: BinderPayload, local: Binder?, context: ModelContext) -> Binder? {
        if remote.deletedAt != nil {
            guard let local else { return nil }
            if local.needsSync { return local }
            if local.syncedBank.hasUnsavedOwnedCards {
                // Deleted elsewhere, but its bank holds an owned card only this
                // device knows about: it stays, as a new binder.
                local.becomeCopy()
                return nil
            }
            // Explicit, since the cascade rule leaves pages behind on iOS 17.x.
            for page in local.pages { context.delete(page) }
            context.delete(local)
            return nil
        }
        if let local {
            if !local.needsSync, remote.updatedAt > local.updatedAt { local.apply(remote) }
            return local
        }
        let binder = Binder(title: remote.title)
        binder.id = remote.id
        binder.createdAt = remote.updatedAt
        binder.apply(remote)
        context.insert(binder)
        return binder
    }

    private func apply(_ remote: PagePayload, local: Page?, binder: Binder?, context: ModelContext) {
        if remote.deletedAt != nil {
            guard let local, !local.needsSync else { return }
            if local.binder == nil, local.syncedBank.hasUnsavedOwnedCards { local.becomeCopy() } else { context.delete(local) }
            return
        }
        // Its binder is gone here. A page outside a binder never had one.
        guard binder != nil || remote.binderId == nil else { return }
        if let local {
            if !local.needsSync, remote.updatedAt > local.updatedAt { local.apply(remote, binder: binder) }
            return
        }
        let page = Page(title: remote.title)
        page.id = remote.id
        page.createdAt = remote.updatedAt
        context.insert(page)
        page.apply(remote, binder: binder)
    }
}

extension PersistentModel {
    /// False once it's deleted, which can happen while another row uploads.
    var stillExists: Bool { !isDeleted && modelContext != nil }
}

/// `SyncRemote` over the Supabase sync functions.
struct SupabaseSyncRemote: SyncRemote {
    let http: SupabaseHTTP
    let accessToken: @Sendable () async throws -> String

    func push(_ binder: BinderPayload) async throws -> SyncWriteResult {
        try await write("sync_binder", binder)
    }

    func push(_ page: PagePayload) async throws -> SyncWriteResult {
        try await write("sync_page", page)
    }

    func delete(kind: SyncTombstone.Kind, id: UUID, at date: Date) async throws {
        _ = try await http.rpc(
            "delete_synced",
            ["kind": kind.rawValue, "target": id.uuidString, "deleted": SupabaseDate.format(date)],
            bearer: try await accessToken()
        )
    }

    func changes(since: Date?) async throws -> ChangeSet {
        var params: [String: Any] = [:]
        if let since { params["since"] = SupabaseDate.format(since) }
        let data = try await http.rpc("my_changes", params, bearer: try await accessToken())
        do {
            return try SupabaseDate.decoder.decode(ChangeSet.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }

    func push(_ bank: BankUpload) async throws -> BankWriteResult {
        let json = try JSONSerialization.jsonObject(with: SupabaseDate.encoder.encode(bank))
        do {
            let data = try await http.rpc("sync_card_bank", ["payload": json], bearer: try await accessToken())
            return (try? JSONDecoder().decode(String.self, from: data)).flatMap(BankWriteResult.init(rawValue:)) ?? .full
        } catch SupabaseError.server(status: 404) {
            // A server without card banks yet: the changes wait here.
            return .gone
        }
    }

    func bankChanges(since: Date?) async throws -> BankChanges? {
        var params: [String: Any] = [:]
        if let since { params["since"] = SupabaseDate.format(since) }
        let data: Data
        do {
            data = try await http.rpc("my_card_banks", params, bearer: try await accessToken())
        } catch SupabaseError.server(status: 404) {
            return nil
        }
        do {
            return try SupabaseDate.decoder.decode(BankChanges.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }

    private func write(_ function: String, _ payload: some Encodable) async throws -> SyncWriteResult {
        let json = try JSONSerialization.jsonObject(with: SupabaseDate.encoder.encode(payload))
        let data = try await http.rpc(function, ["payload": json], bearer: try await accessToken())
        let result = (try? JSONDecoder().decode(String.self, from: data)) ?? "saved"
        return SyncWriteResult(rawValue: result) ?? .saved
    }
}

extension SupabaseSyncRemote {
    /// Syncs as `user` only: stops if they sign out, or someone else signs in, part way.
    init(http: SupabaseHTTP, auth: AuthService, user: UUID) {
        self.http = http
        accessToken = { @MainActor in
            guard auth.session?.userID == user else { throw CancellationError() }
            return try await auth.validAccessToken()
        }
    }
}
