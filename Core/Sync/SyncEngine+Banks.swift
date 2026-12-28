import Foundation
import SwiftData

/// Card banks travel on their own, card by card (`CardBank+Sync`), after the
/// binders and pages they belong to.
extension SyncEngine {
    /// Owned cards a page had from its bank until another device's copy of the
    /// page replaced it.
    struct ReplacedCards {
        let page: Page
        let cards: [CardRef]
    }

    /// Uploads bank changes. What goes wrong comes back instead of being
    /// thrown, so a bank can't stop binders and pages from downloading.
    func pushBanksOrProblem(user: UUID, remote: any SyncRemote, context: ModelContext) async throws -> (any Error)? {
        do {
            try await pushBanks(remote: remote, context: context) { [self] in isOn(for: user) }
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

    /// Uploads bank changes. A bank whose binder or page is gone from the
    /// account keeps its changes; the download that follows deals with it.
    func pushBanks(remote: any SyncRemote, context: ModelContext, while allowed: () -> Bool) async throws {
        BinderStore(context: context).moveBanksToBinders()
        for holder in try bankHolders(context) where holder.stillExists {
            guard allowed() else { throw CancellationError() }
            var bank = holder.syncedBank
            if bank.pending == nil {
                bank.beginSync()
                holder.syncedBank = bank
            }
            guard let upload = bank.upload(for: holder.id), try await remote.push(upload) == .saved else { continue }
            guard holder.stillExists else { continue }
            // An edit made during the upload still has to go up.
            var current = holder.syncedBank
            current.confirm(bank)
            holder.syncedBank = current
        }
        try context.save()
    }

    /// Brings down what changed in the account's banks since the last time.
    func pullBanks(user: UUID, remote: any SyncRemote, context: ModelContext) async throws {
        let key = Self.lastBankPullKey(user)
        guard let changes = try await remote.bankChanges(since: defaults.object(forKey: key) as? Date) else { return }
        guard isOn(for: user) else { throw CancellationError() }
        let knowsEveryBank = try apply(changes, context: context)
        try context.save()
        // Otherwise ask again from the same place once the binder is here.
        if knowsEveryBank { defaults.set(changes.serverTime, forKey: key) }
    }

    /// False when a card is for a binder or page that isn't on this device yet.
    @discardableResult
    func apply(_ changes: BankChanges, context: ModelContext) throws -> Bool {
        var holders: [UUID: any BankHolder] = [:]
        for binder in try context.fetch(FetchDescriptor<Binder>()) { holders[binder.id] = binder }
        for page in try context.fetch(FetchDescriptor<Page>()) { holders[page.id] = page }
        var knowsEveryBank = true
        for (id, cards) in Dictionary(grouping: changes.cards, by: \.bankId) {
            guard let holder = holders[id] else {
                if cards.contains(where: { !$0.removed }) { knowsEveryBank = false }
                continue
            }
            var bank = holder.syncedBank
            bank.apply(cards)
            if bank != holder.syncedBank { holder.syncedBank = bank }
        }
        // A page that joined a binder on another device brings its bank along.
        BinderStore(context: context).moveBanksToBinders()
        return knowsEveryBank
    }

    /// Puts replaced cards back in the bank they came from, still owned, unless
    /// they're owned somewhere else by now.
    func rescue(_ replaced: [ReplacedCards], context: ModelContext) throws {
        guard !replaced.isEmpty else { return }
        var owned = Set(try context.fetch(FetchDescriptor<Page>()).ownedCards.map(\.printingKey))
        for item in replaced where item.page.stillExists {
            var bank = item.page.bank
            for card in item.cards where owned.insert(card.printingKey).inserted { bank.keepOwned(card) }
            item.page.bank = bank
        }
        try context.save()
    }

    private func bankHolders(_ context: ModelContext) throws -> [any BankHolder] {
        let binders = try context.fetch(FetchDescriptor<Binder>(predicate: #Predicate { $0.bankData != nil }))
        let pages = try context.fetch(FetchDescriptor<Page>(predicate: #Predicate { $0.bankData != nil }))
        return binders.map { $0 as any BankHolder } + pages.map { $0 as any BankHolder }
    }

    /// Not named like the binders' last pull, which also says who owns this device.
    static func lastBankPullKey(_ user: UUID) -> String { "sync.bankPull.\(user)" }
}

/// What keeps a bank of its own: a binder, or a page outside one.
protocol BankHolder: PersistentModel {
    var id: UUID { get }
    var bankData: Data? { get set }
}

extension Binder: BankHolder {}
extension Page: BankHolder {}

extension BankHolder {
    var syncedBank: CardBank {
        get { CardBank(data: bankData) }
        set { bankData = newValue.data }
    }

    /// Its bank belongs to a new copy, so all of it is new to the account.
    func markBankUnsynced() {
        guard bankData != nil else { return }
        var bank = syncedBank
        bank.markUnsynced()
        syncedBank = bank
    }
}

extension Page {
    /// Owned cards from the bank that `remote` would take off this page.
    func bankCardsReplaced(by remote: PageGrid) -> [CardRef] {
        let kept = AlreadyOwned.printings(in: [remote])
        let bank = self.bank
        return grid.slots.compactMap { slot in
            guard slot.state == .owned, let card = slot.card, !kept.contains(card.printingKey),
                  bank.wasPlaced(card.printingKey) else { return nil }
            return card
        }
    }
}
