import Foundation
import SwiftData

/// Wishlist cards that aren't on a page (Chris, 2026-12-24). The ones a page
/// wants travel with the page. This device remembers which cards the account
/// had, so any difference is a change made here, and it goes up. A change made
/// here wins over one from the account.
extension SyncEngine {
    /// What goes wrong comes back instead of being thrown, as for owned cards.
    func syncWishlistOrProblem(user: UUID, remote: any SyncRemote, context: ModelContext) async throws -> (any Error)? {
        do {
            try await syncWishlist(user: user, remote: remote, context: context)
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

    private func syncWishlist(user: UUID, remote: any SyncRemote, context: ModelContext) async throws {
        let pullKey = Self.lastWishlistPullKey(user), knownKey = Self.knownWishlistKey(user)
        guard let changes = try await remote.wishlistChanges(since: defaults.object(forKey: pullKey) as? Date) else { return }
        guard isOn(for: user) else { throw CancellationError() }
        var known = Set(defaults.stringArray(forKey: knownKey) ?? [])
        try apply(changes, known: &known, context: context)
        try context.save()
        defaults.set(known.sorted(), forKey: knownKey)
        defaults.set(changes.serverTime, forKey: pullKey)

        let here = try wishlistItems(context)
        let added = here.filter { !known.contains($0.key) }.compactMap { key, items in
            items.first.map { WishlistUpload.Item(key: key, card: $0.card.map(CardBank.stored), wanted: true, addedAt: $0.createdAt) }
        }
        let removed = known.subtracting(here.keys).map {
            WishlistUpload.Item(key: $0, card: nil, wanted: false, addedAt: .now)
        }
        let unsent = (added + removed).sorted { $0.key < $1.key }
        for start in stride(from: 0, to: unsent.count, by: WishlistUpload.batch) {
            guard isOn(for: user) else { throw CancellationError() }
            let batch = Array(unsent[start..<min(start + WishlistUpload.batch, unsent.count)])
            guard try await remote.push(WishlistUpload(cards: batch)) else { return }
            for item in batch {
                if item.wanted { known.insert(item.key) } else { known.remove(item.key) }
            }
            defaults.set(known.sorted(), forKey: knownKey)
        }
    }

    /// `known` becomes what the account has.
    private func apply(_ changes: WishlistChanges, known: inout Set<String>, context: ModelContext) throws {
        let here = try wishlistItems(context)
        let owned = OwnedLibrary(context: context).owned
        for item in changes.cards {
            let isHere = here[item.key] != nil
            let changedHere = isHere != known.contains(item.key)
            if item.wanted { known.insert(item.key) } else { known.remove(item.key) }
            if changedHere || isHere == item.wanted { continue }
            if !item.wanted {
                here[item.key]?.forEach(context.delete)
            } else if let card = item.card, !owned.printings.contains(item.key) {
                // One owned here stays off, and comes off the account next.
                context.insert(WishlistItem(card: card, now: item.addedAt))
            }
        }
    }

    private func wishlistItems(_ context: ModelContext) throws -> [String: [WishlistItem]] {
        var items: [String: [WishlistItem]] = [:]
        for item in try context.fetch(FetchDescriptor<WishlistItem>(sortBy: [SortDescriptor(\.createdAt)])) {
            if let key = item.card?.printingKey { items[key, default: []].append(item) }
        }
        return items
    }

    /// The next sync starts from everything in the account and on this device.
    func forgetWishlistSync(for user: UUID) {
        defaults.removeObject(forKey: Self.lastWishlistPullKey(user))
        defaults.removeObject(forKey: Self.knownWishlistKey(user))
    }

    /// Not named like the binders' last pull, which also says who owns this device.
    private static func lastWishlistPullKey(_ user: UUID) -> String { "sync.wishlistPull.\(user)" }
    private static func knownWishlistKey(_ user: UUID) -> String { "sync.wishlistKnown.\(user)" }
}

/// Wire format for `sync_wishlist_cards`.
struct WishlistUpload: Encodable, Equatable, Sendable {
    static let batch = 500

    struct Item: Encodable, Equatable, Sendable {
        let key: String
        let card: CardRef?
        let wanted: Bool
        let addedAt: Date
    }

    let cards: [Item]
}

/// Wire format for `my_wishlist_cards`.
struct WishlistChanges: Decodable, Equatable, Sendable {
    struct Item: Decodable, Equatable, Sendable {
        let key: String
        /// Nil once it's off the list.
        let card: CardRef?
        let wanted: Bool
        let addedAt: Date
    }

    var cards: [Item]
    var serverTime: Date
}

extension SupabaseSyncRemote {
    func push(_ cards: WishlistUpload) async throws -> Bool {
        let json = try JSONSerialization.jsonObject(with: SupabaseDate.encoder.encode(cards))
        let data = try await http.rpc("sync_wishlist_cards", ["payload": json], bearer: try await accessToken())
        return (try? JSONDecoder().decode(String.self, from: data)) == "saved"
    }

    func wishlistChanges(since: Date?) async throws -> WishlistChanges? {
        var params: [String: Any] = [:]
        if let since { params["since"] = SupabaseDate.format(since) }
        let data: Data
        do {
            data = try await http.rpc("my_wishlist_cards", params, bearer: try await accessToken())
        } catch SupabaseError.server(status: 404) {
            // A server without the list yet: it waits here.
            return nil
        }
        do {
            return try SupabaseDate.decoder.decode(WishlistChanges.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}
