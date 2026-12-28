import Foundation
import SwiftData

/// The owned list travels on its own, before binders and pages, so their marks
/// can follow it. For each card the later change wins, and a tie keeps it owned.
extension SyncEngine {
    /// Downloads, then uploads. What goes wrong comes back instead of being
    /// thrown, so the list can't stop binders and pages from syncing.
    func syncOwnedOrProblem(user: UUID, remote: any SyncRemote, context: ModelContext) async throws -> (any Error)? {
        do {
            try await syncOwned(user: user, remote: remote, context: context)
            return nil
        } catch SupabaseError.offline {
            throw SupabaseError.offline
        } catch SupabaseError.unreachable {
            throw SupabaseError.unreachable
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return error
        }
    }

    private func syncOwned(user: UUID, remote: any SyncRemote, context: ModelContext) async throws {
        // The first sync can come before the app has listed what pages mark owned.
        if try context.fetchCount(FetchDescriptor<OwnedCard>()) == 0 { OwnedLibrary(context: context).adoptMarks() }
        let key = Self.lastOwnedPullKey(user)
        guard let changes = try await remote.ownedChanges(since: defaults.object(forKey: key) as? Date) else { return }
        guard isOn(for: user) else { throw CancellationError() }
        try apply(changes, context: context)
        try context.save()
        defaults.set(changes.serverTime, forKey: key)

        let unsent = try context.fetch(FetchDescriptor<OwnedCard>(
            predicate: #Predicate { $0.needsSync == true }, sortBy: [SortDescriptor(\.printingKey)]
        ))
        for start in stride(from: 0, to: unsent.count, by: OwnedUpload.batch) {
            guard isOn(for: user) else { throw CancellationError() }
            let batch = unsent[start..<min(start + OwnedUpload.batch, unsent.count)].filter(\.stillExists)
            let upload = OwnedUpload(cards: batch.map(OwnedUpload.Item.init))
            guard try await remote.push(upload) else { return }
            for (record, sent) in zip(batch, upload.cards) where record.stillExists {
                // One changed during the upload still has to go up.
                if record.editedAt == sent.editedAt { record.needsSync = false }
            }
        }
        try context.save()
    }

    func apply(_ changes: OwnedChanges, context: ModelContext) throws {
        var records = Dictionary(
            try context.fetch(FetchDescriptor<OwnedCard>()).map { ($0.printingKey, $0) }, uniquingKeysWith: { first, _ in first }
        )
        for item in changes.cards {
            let local = records[item.key]
            if let local, local.needsSync {
                // This one's change goes up next, if the account's isn't newer.
                if local.editedAt > item.editedAt || (local.editedAt == item.editedAt && local.isOwned) { continue }
            }
            // A card marked wanted is noted even when it's new here, so an old
            // page can't bring it back.
            guard let card = item.card ?? local?.card ?? CardRef(unlisted: item.key) else { continue }
            let record = local ?? OwnedCard(card: card)
            if local == nil {
                context.insert(record)
                records[item.key] = record
            }
            record.isOwned = item.owned
            if item.owned { record.card = card }
            record.conditionRaw = item.condition
            record.editedAt = item.editedAt
            record.needsSync = false
        }
        if !changes.cards.isEmpty { OwnedLibrary(context: context).markAllPages() }
    }

    /// Not named like the binders' last pull, which also says who owns this device.
    static func lastOwnedPullKey(_ user: UUID) -> String { "sync.ownedPull.\(user)" }
}

private extension CardRef {
    /// Enough of a card to note that it isn't owned.
    init?(unlisted key: String) {
        let parts = key.split(separator: "#", maxSplits: 1).map(String.init)
        guard let id = parts.first else { return nil }
        self.init(id: id, name: "", setName: "", number: "", language: .en)
        variant = parts.count > 1 ? parts[1] : nil
    }
}

/// Wire format for `sync_owned_cards`.
struct OwnedUpload: Encodable, Equatable, Sendable {
    static let batch = 500

    struct Item: Encodable, Equatable, Sendable {
        let key: String
        let card: CardRef?
        let owned: Bool
        let condition: String?
        let editedAt: Date

        init(_ record: OwnedCard) {
            key = record.printingKey
            card = record.isOwned ? record.card : nil
            owned = record.isOwned
            condition = record.conditionRaw
            editedAt = record.editedAt
        }
    }

    let cards: [Item]
}

/// Wire format for `my_owned_cards`.
struct OwnedChanges: Decodable, Equatable, Sendable {
    struct Item: Decodable, Equatable, Sendable {
        let key: String
        /// Nil once it isn't owned.
        let card: CardRef?
        let owned: Bool
        let condition: String?
        let editedAt: Date
    }

    var cards: [Item]
    var serverTime: Date
}

extension SupabaseSyncRemote {
    func push(_ cards: OwnedUpload) async throws -> Bool {
        let json = try JSONSerialization.jsonObject(with: SupabaseDate.encoder.encode(cards))
        let data = try await http.rpc("sync_owned_cards", ["payload": json], bearer: try await accessToken())
        return (try? JSONDecoder().decode(String.self, from: data)) == "saved"
    }

    func ownedChanges(since: Date?) async throws -> OwnedChanges? {
        var params: [String: Any] = [:]
        if let since { params["since"] = SupabaseDate.format(since) }
        let data: Data
        do {
            data = try await http.rpc("my_owned_cards", params, bearer: try await accessToken())
        } catch SupabaseError.server(status: 404) {
            // A server without the list yet: it waits here.
            return nil
        }
        do {
            return try SupabaseDate.decoder.decode(OwnedChanges.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}
