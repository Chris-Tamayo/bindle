import Foundation
import SwiftData

/// A user's binder. Local-first: lives in SwiftData on device; cloud sync
/// arrives in Phase 3.
@Model
final class Binder {
    @Attribute(.unique) var id: UUID
    var title: String
    var binderDescription: String
    var defaultLayoutRaw: String
    var languageFocusRaw: String
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
    var archivedAt: Date?
    /// True when this binder has local changes the server hasn't seen (Phase 3 sync).
    var needsSync: Bool = true
    /// Set when the binder was generated as a master set (Phase 6).
    var completeSetID: String?
    var completeSetCardCount: Int?
    /// The master set's name, so its progress can be told apart from other
    /// pages in the same binder. Nil on master sets made before v1.4.
    var completeSetName: String?
    /// The master set's tier (`SetTier`). Nil on sets made before tiers: Standard.
    var completeSetTierRaw: String?
    /// A custom master set's Pokémon, one per line (`CustomMasterSet`). Nil on set master sets.
    var completeSetSpeciesRaw: String?

    /// No longer used: cover colours were removed on 2026-12-23. Kept so
    /// stores made before then open unchanged.
    var coverColorRaw: String?
    /// The background of every page in this binder (`PageBackground`); nil is `standard`.
    var pageBackgroundRaw: String?
    /// The binder's card bank (`CardBank`), shared by every page in it.
    /// Backed up on its own, never published. Nil until first used.
    var bankData: Data?

    /// Cards being considered for any page in this binder. It keeps its
    /// own list of changes to upload, so it doesn't queue the binder.
    var bank: CardBank {
        get { CardBank(data: bankData) }
        set { bankData = newValue.data }
    }

    var pageBackground: PageBackground {
        get { PageBackground(saved: pageBackgroundRaw) }
        set { pageBackgroundRaw = newValue == .standard ? nil : newValue.rawValue }
    }

    /// The Pokémon a custom master set collects, or nil.
    var customSetSpecies: [String]? {
        completeSetSpeciesRaw.map { $0.split(separator: "\n").map(String.init) }
    }

    /// Which cards the binder's master set counts, or nil without one.
    var setScope: BinderDashboard.SetScope? {
        guard completeSetID != nil else { return nil }
        return .init(
            name: completeSetName, language: CardLanguage(rawValue: languageFocusRaw) ?? .en,
            tier: completeSetTier, species: customSetSpecies
        )
    }

    var completeSetTier: SetTier {
        get { completeSetTierRaw.flatMap(SetTier.init(rawValue:)) ?? .standard }
        set { completeSetTierRaw = newValue.rawValue }
    }

    @Relationship(deleteRule: .cascade, inverse: \Page.binder)
    var pages: [Page] = []

    /// The folder it sits in on the Collection tab, if any. Device-only.
    var folder: BinderFolder?

    init(
        title: String,
        description: String = "",
        defaultLayout: PageLayout = .default,
        languageFocus: CardLanguage = .en,
        sortOrder: Int = 0,
        now: Date = .now
    ) {
        id = UUID()
        self.title = title
        binderDescription = description
        defaultLayoutRaw = defaultLayout.rawValue
        languageFocusRaw = languageFocus.rawValue
        self.sortOrder = sortOrder
        createdAt = now
        updatedAt = now
        pageBackgroundRaw = PageBackground.black.rawValue
    }

    var defaultLayout: PageLayout {
        get { PageLayout(rawValue: defaultLayoutRaw) ?? .default }
        set { defaultLayoutRaw = newValue.rawValue }
    }

    /// Marks a local edit.
    func touch(_ now: Date = .now) {
        updatedAt = now
        needsSync = true
    }

    var orderedPages: [Page] {
        pages.sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    /// Owned / filled across every page, for the binder list.
    var progress: PageProgress {
        let all = pages.map(\.grid.progress)
        return PageProgress(
            owned: all.map(\.owned).reduce(0, +),
            wanted: all.map(\.wanted).reduce(0, +),
            capacity: all.map(\.capacity).reduce(0, +)
        )
    }
}

/// One binder page. The grid is stored as a Codable value so layout and slot
/// rules stay in the pure, unit-tested `PageGrid`.
@Model
final class Page {
    @Attribute(.unique) var id: UUID
    var title: String
    var pageDescription: String
    var tags: [String]
    /// Local pages are private until published (Phase 4).
    var isPublic: Bool
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
    var gridData: Data
    /// True when this page has local changes the server hasn't seen (Phase 3 sync).
    var needsSync: Bool = true
    /// Set when this page is a saved copy of someone's public page (Phase 5).
    var sourcePageID: UUID?
    /// Who made the page this was copied from. Kept, but not shown on the copy (Chris, 2026-12-24).
    var sourceCreatorUsername: String?
    /// A standalone page's own card bank (`CardBank`). Pages in a binder use
    /// the binder's bank; theirs is moved there (`BinderStore.moveBanksToBinders`).
    /// Backed up on its own, never published. Nil until first used.
    var bankData: Data?
    /// Made by a master set, not by hand: it doesn't use up a free page and
    /// can't be published. Cleared when the page moves to another binder.
    var isSetPage: Bool = false
    var binder: Binder?

    init(title: String, layout: PageLayout = .default, sortOrder: Int = 0, now: Date = .now) {
        id = UUID()
        self.title = title
        pageDescription = ""
        tags = []
        isPublic = false
        self.sortOrder = sortOrder
        createdAt = now
        updatedAt = now
        gridData = Self.encode(PageGrid(layout: layout))
    }

    /// The page's grid. Setting it saves, bumps `updatedAt` and queues a sync.
    var grid: PageGrid {
        get { (try? JSONDecoder().decode(PageGrid.self, from: gridData)) ?? PageGrid() }
        set {
            gridData = Self.encode(newValue)
            touch()
        }
    }

    /// Makes the owned marks match what you own; false when they already did.
    /// It uploads, but it isn't an edit: "recently edited" keeps its order and
    /// a newer edit from another device still wins.
    func setMarks(_ owned: OwnedSet) -> Bool {
        let grid = self.grid, marked = grid.marked(owned)
        guard marked != grid else { return false }
        gridData = Self.encode(marked)
        needsSync = true
        return true
    }

    /// Cards being considered for this page: its binder's bank, shared by
    /// every page in the binder, or a standalone page's own. It keeps
    /// its own list of changes to upload, so it doesn't queue the page.
    var bank: CardBank {
        get { binder?.bank ?? ownBank }
        set {
            if let binder { binder.bank = newValue } else { ownBank = newValue }
        }
    }

    /// The bank stored on this page itself.
    var ownBank: CardBank {
        get { CardBank(data: bankData) }
        set { bankData = newValue.data }
    }

    /// Takes everything out of the page's own bank, as it joins a binder's.
    func emptyOwnBank() -> CardBank {
        let taken = ownBank
        var bank = taken
        bank.removeAll()
        bankData = bank.data
        return taken
    }

    /// Puts a bank card in a pocket; the pocket's card, if any, goes to the bank.
    func placeFromBank(_ id: String, into pocket: Int, state: SlotState) {
        var grid = self.grid
        var bank = self.bank
        CardBank.place(id, into: pocket, state: state, grid: &grid, bank: &bank)
        self.bank = bank
        self.grid = grid
    }

    /// Moves a pocket's card into the bank; false when it had to stay.
    @discardableResult
    func stashInBank(_ pocket: Int) -> Bool {
        var grid = self.grid
        var bank = self.bank
        guard CardBank.stash(pocket, grid: &grid, bank: &bank) else { return false }
        self.bank = bank
        self.grid = grid
        return true
    }

    /// Marks a local edit.
    func touch(_ now: Date = .now) {
        updatedAt = now
        needsSync = true
    }

    private static func encode(_ grid: PageGrid) -> Data {
        (try? JSONEncoder().encode(grid)) ?? Data()
    }
}

/// A local delete the server hasn't seen yet. Removed once synced.
@Model
final class SyncTombstone {
    enum Kind: String { case binder, page }

    var kindRaw: String
    var targetID: UUID
    var deletedAt: Date

    init(kind: Kind, targetID: UUID, deletedAt: Date = .now) {
        kindRaw = kind.rawValue
        self.targetID = targetID
        self.deletedAt = deletedAt
    }

    var kind: Kind { Kind(rawValue: kindRaw) ?? .page }
}
