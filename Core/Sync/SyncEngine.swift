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
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: First sign-in consent

    /// Whether this user chose to upload this device's binders. Nil until asked.
    func uploadConsent(for user: UUID) -> Bool? {
        defaults.object(forKey: "sync.consent.\(user)") as? Bool
    }

    func setUploadConsent(_ consent: Bool, for user: UUID) {
        defaults.set(consent, forKey: "sync.consent.\(user)")
    }

    private func lastPull(for user: UUID) -> Date? {
        defaults.object(forKey: "sync.lastPull.\(user)") as? Date
    }

    private func setLastPull(_ date: Date, for user: UUID) {
        defaults.set(date, forKey: "sync.lastPull.\(user)")
    }

    // MARK: Sync

    /// Runs one push + pull. Safe to call often; a call while syncing is ignored.
    func sync(user: UUID, remote: any SyncRemote, context: ModelContext) async {
        guard status != .syncing else { return }
        guard uploadConsent(for: user) == true else { return }
        status = .syncing
        do {
            try await push(remote: remote, context: context)
            let changes = try await remote.changes(since: lastPull(for: user))
            try apply(changes, context: context)
            try context.save()
            setLastPull(changes.serverTime, for: user)
            status = .synced(.now)
        } catch SupabaseError.offline {
            status = .failed("You're offline. Changes are saved on this device and will sync later.")
        } catch {
            status = .failed("Sync didn't finish. Try again in a moment.")
        }
    }

    func push(remote: any SyncRemote, context: ModelContext) async throws {
        for tombstone in try context.fetch(FetchDescriptor<SyncTombstone>()) {
            try await remote.delete(kind: tombstone.kind, id: tombstone.targetID, at: tombstone.deletedAt)
            context.delete(tombstone)
        }
        let dirtyBinders = #Predicate<Binder> { $0.needsSync == true }
        let binders = try context.fetch(FetchDescriptor(predicate: dirtyBinders))
        for binder in binders {
            _ = try await remote.push(binder.payload)
            binder.needsSync = false
        }
        let dirtyPages = #Predicate<Page> { $0.needsSync == true }
        let pages = try context.fetch(FetchDescriptor(predicate: dirtyPages))
        for page in pages {
            guard let payload = page.payload else { continue }
            _ = try await remote.push(payload)
            page.needsSync = false
        }
    }

    func apply(_ changes: ChangeSet, context: ModelContext) throws {
        var bindersByID = Dictionary(
            uniqueKeysWithValues: try context.fetch(FetchDescriptor<Binder>()).map { ($0.id, $0) }
        )
        let pagesByID = Dictionary(
            uniqueKeysWithValues: try context.fetch(FetchDescriptor<Page>()).map { ($0.id, $0) }
        )
        for remote in changes.binders {
            bindersByID[remote.id] = apply(remote, local: bindersByID[remote.id], context: context)
        }
        for remote in changes.pages {
            apply(remote, local: pagesByID[remote.id], binder: bindersByID[remote.binderId], context: context)
        }
    }

    /// Applies one remote binder. Returns the local binder that now exists, if any.
    private func apply(_ remote: BinderPayload, local: Binder?, context: ModelContext) -> Binder? {
        if remote.deletedAt != nil {
            guard let local else { return nil }
            if local.needsSync { return local }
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
            if let local, !local.needsSync { context.delete(local) }
            return
        }
        guard let binder else { return }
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

    private func write(_ function: String, _ payload: some Encodable) async throws -> SyncWriteResult {
        let json = try JSONSerialization.jsonObject(with: SupabaseDate.encoder.encode(payload))
        let data = try await http.rpc(function, ["payload": json], bearer: try await accessToken())
        let result = (try? JSONDecoder().decode(String.self, from: data)) ?? "saved"
        return SyncWriteResult(rawValue: result) ?? .saved
    }
}
