import Foundation
import SwiftData

/// Whose binders are on this device, and whether they sync.
///
/// Sync is on for whoever signs in (owner, 2026-12-22). The one exception:
/// binders that already sync with a different account wait until the person
/// says they belong in this one too.
extension SyncEngine {
    // MARK: On or off

    /// On unless this user switched it off.
    func isOn(for user: UUID) -> Bool {
        _ = settingsVersion
        return defaults.object(forKey: Self.onKey(user)) as? Bool ?? true
    }

    func setOn(_ isOn: Bool, for user: UUID) {
        // Both sides may have changed while it was off.
        if isOn, !self.isOn(for: user) { defaults.set(true, forKey: Self.catchUpKey(user)) }
        defaults.set(isOn, forKey: Self.onKey(user))
        settingsVersion += 1
    }

    // MARK: Whose binders these are

    /// The account this device's binders sync with. Nil until the first sync.
    var deviceOwner: UUID? {
        _ = settingsVersion
        if let owner = defaults.string(forKey: Self.ownerKey) { return UUID(uuidString: owner) }
        // Installs from before owners were recorded: whoever synced here last.
        let prefix = Self.lastPullKey("")
        return defaults.dictionaryRepresentation()
            .compactMap { key, value in (value as? Date).map { (key, $0) } }
            .filter { $0.0.hasPrefix(prefix) }
            .max { $0.1 < $1.1 }
            .flatMap { UUID(uuidString: String($0.0.dropFirst(prefix.count))) }
    }

    /// True when this device's binders sync with someone else's account.
    /// Nothing syncs for `user` until they add them or the device has none.
    func belongsToAnotherAccount(than user: UUID) -> Bool {
        deviceOwner.map { $0 != user } ?? false
    }

    /// Puts this device's binders in `user`'s account as well. They become new,
    /// private copies, so the other account's own are never touched.
    func addDeviceBinders(to user: UUID, context: ModelContext) throws {
        try makeEverythingCopies(context)
        setDeviceOwner(user)
        setOn(true, for: user)
    }

    /// After `user` deletes their account. The server's copies are gone, so the
    /// binders here are only on this device again, ready for another account.
    func accountDeleted(_ user: UUID, context: ModelContext) throws {
        if !belongsToAnotherAccount(than: user) {
            try makeEverythingCopies(context)
            defaults.removeObject(forKey: Self.ownerKey)
        }
        for key in [Self.onKey(user), Self.lastPullKey(user.uuidString), Self.catchUpKey(user), Self.lastBankPullKey(user),
                    Self.lastOwnedPullKey(user)] {
            defaults.removeObject(forKey: key)
        }
        forgetWishlistSync(for: user)
        settingsVersion += 1
    }

    private func makeEverythingCopies(_ context: ModelContext) throws {
        for binder in try context.fetch(FetchDescriptor<Binder>()) { binder.becomeCopy() }
        for page in try context.fetch(FetchDescriptor<Page>()) where page.binder == nil { page.becomeCopy() }
        // Deletes waiting to sync were for the old account.
        for tombstone in try context.fetch(FetchDescriptor<SyncTombstone>()) { context.delete(tombstone) }
        // The same for cards marked wanted. What's owned here is owned there too.
        for record in try context.fetch(FetchDescriptor<OwnedCard>()) {
            if record.isOwned { record.touch() } else { context.delete(record) }
        }
        try context.save()
    }

    /// Records `user` as the owner if nobody else is. False when the binders
    /// here belong to another account.
    func claimDevice(for user: UUID, context: ModelContext) throws -> Bool {
        if deviceOwner == user {
            // Written down for installs that only had a last sync to go by.
            if defaults.string(forKey: Self.ownerKey) == nil { defaults.set(user.uuidString, forKey: Self.ownerKey) }
            return true
        }
        if deviceOwner != nil {
            // Pending deletes count: they still have to reach their account.
            guard try context.fetchCount(FetchDescriptor<Binder>()) == 0,
                  try context.fetchCount(FetchDescriptor<Page>()) == 0,
                  try context.fetchCount(FetchDescriptor<SyncTombstone>()) == 0,
                  try context.fetchCount(FetchDescriptor<WishlistItem>()) == 0,
                  try context.fetchCount(FetchDescriptor<OwnedCard>(predicate: #Predicate { $0.isOwned || $0.needsSync })) == 0
            else { return false }
            // What's left says which cards the other account no longer owns.
            for record in try context.fetch(FetchDescriptor<OwnedCard>()) { context.delete(record) }
        }
        setDeviceOwner(user)
        return true
    }

    private func setDeviceOwner(_ user: UUID) {
        defaults.set(user.uuidString, forKey: Self.ownerKey)
        // Start from everything in the account, not from an earlier stay here.
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.lastPullKey("")) {
            defaults.removeObject(forKey: key)
        }
        defaults.removeObject(forKey: Self.lastBankPullKey(user))
        defaults.removeObject(forKey: Self.lastOwnedPullKey(user))
        forgetWishlistSync(for: user)
        defaults.set(true, forKey: Self.catchUpKey(user))
        settingsVersion += 1
    }

    // MARK: Catching up

    /// The first sync with an account, the first after a time switched off, and
    /// once for pages outside a binder, which didn't sync before 2026-12-23.
    func needsCatchUp(for user: UUID) -> Bool {
        defaults.bool(forKey: Self.catchUpKey(user)) || !defaults.bool(forKey: Self.loosePagesKey(user))
    }

    /// Before the upload: anything changed both here and in the account since
    /// they last matched is kept twice, so neither version is lost.
    func prepareToCatchUp(with changes: ChangeSet, user: UUID, context: ModelContext) throws {
        let lastPull = lastPull(for: user) ?? .distantPast
        let remoteBinders = Dictionary(changes.binders.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let remotePages = Dictionary(changes.pages.map { ($0.id, $0) }, uniquingKeysWith: { $1 })

        for binder in try context.fetch(FetchDescriptor<Binder>()) {
            let edited = binder.needsSync || binder.pages.contains(where: \.needsSync)
            if edited, remoteBinders[binder.id]?.deletedAt != nil {
                // Deleted elsewhere but edited here: it stays, as a new binder.
                binder.becomeCopy()
            }
        }
        for page in try context.fetch(FetchDescriptor<Page>()) where page.needsSync {
            let local = page.payload
            guard let remote = remotePages[page.id], !remote.matches(local),
                  remote.updatedAt > lastPull || remote.updatedAt > local.updatedAt else { continue }
            if remote.deletedAt == nil {
                page.title = String(page.title.prefix(80 - Self.copySuffix.count)) + Self.copySuffix
            }
            page.becomeCopy()
        }
        // Saved before the pull brings in rows with the old ids.
        try context.save()
        try stampUnsynced(context: context, remoteBinders: remoteBinders)
    }

    static let copySuffix = " (this iPhone)"

    /// Other devices ask for what changed since their last pull, by edit time.
    /// Binders made before sync was on get today's date, so they aren't missed.
    /// Milliseconds apart, so "recently edited" keeps its order.
    private func stampUnsynced(context: ModelContext, remoteBinders: [UUID: BinderPayload]) throws {
        let binders = try context.fetch(FetchDescriptor<Binder>(predicate: #Predicate { $0.needsSync == true }))
            // A newer name or order from another device still wins.
            .filter { binder in remoteBinders[binder.id].map { $0.updatedAt <= binder.updatedAt } ?? true }
        let pages = try context.fetch(FetchDescriptor<Page>(predicate: #Predicate { $0.needsSync == true }))
        let now = Date.now
        func date(_ index: Int, of count: Int) -> Date { now.addingTimeInterval(Double(index - count) / 1000) }
        for (index, binder) in binders.sorted(by: { $0.updatedAt < $1.updatedAt }).enumerated() {
            binder.touch(date(index, of: binders.count))
        }
        for (index, page) in pages.sorted(by: { $0.updatedAt < $1.updatedAt }).enumerated() {
            page.touch(date(index, of: pages.count))
        }
        try context.save()
    }

    func finishedSync(at serverTime: Date, for user: UUID) {
        defaults.set(serverTime, forKey: Self.lastPullKey(user.uuidString))
        defaults.removeObject(forKey: Self.catchUpKey(user))
        defaults.set(true, forKey: Self.loosePagesKey(user))
    }

    func lastPull(for user: UUID) -> Date? {
        defaults.object(forKey: Self.lastPullKey(user.uuidString)) as? Date
    }

    // MARK: Sharing and publishing

    /// Uploads what's here so the server can share or publish it, which turns
    /// sync on. Throws a message to show when it can't.
    func syncToShare(user: UUID, remote: any SyncRemote, context: ModelContext) async throws {
        try checkBindersBelong(to: user, context: context)
        setOn(true, for: user)
        await sync(user: user, remote: remote, context: context)
        if case .failed(let message) = status { throw SupabaseError.message(message) }
    }

    /// The server can't work with binders that another account owns.
    func checkBindersBelong(to user: UUID, context: ModelContext) throws {
        guard try !claimDevice(for: user, context: context) else { return }
        throw SupabaseError.message(
            "The binders on this iPhone sync with a different account. "
                + "To add them to this one, go to Profile, then Settings, then Sync."
        )
    }

    // MARK: Keys

    private static let ownerKey = "sync.owner"
    /// The name is from when sync asked first; a yes or no then still counts.
    private static func onKey(_ user: UUID) -> String { "sync.consent.\(user)" }
    private static func catchUpKey(_ user: UUID) -> String { "sync.catchUp.\(user)" }
    private static func loosePagesKey(_ user: UUID) -> String { "sync.loosePages.\(user)" }
    private static func lastPullKey(_ user: String) -> String { "sync.lastPull.\(user)" }
}

private extension PagePayload {
    /// The same page as far as a person can tell, whenever it was saved. The
    /// owned list decides the marks, so they don't make it a different page.
    func matches(_ other: PagePayload) -> Bool {
        deletedAt == other.deletedAt && title == other.title && description == other.description
            && tags == other.tags && binderId == other.binderId && grid.savedCopy() == other.grid.savedCopy()
    }
}

extension Binder {
    /// A binder the server hasn't seen, with the same content and pages.
    func becomeCopy() {
        id = UUID()
        needsSync = true
        markBankUnsynced()
        for page in pages { page.becomeCopy() }
    }
}

extension Page {
    /// Copies start private, whatever the original was.
    func becomeCopy() {
        id = UUID()
        isPublic = false
        needsSync = true
        markBankUnsynced()
    }
}
