import Foundation
import SwiftData
import SwiftUI

/// Binder and page operations used by the views. Keeps ordering, copying and
/// deletion rules out of SwiftUI so they can be unit tested.
@MainActor
struct BinderStore {
    let context: ModelContext

    @discardableResult
    func createBinder(title: String, layout: PageLayout = .default) -> Binder {
        let existing = (try? context.fetch(FetchDescriptor<Binder>())) ?? []
        let binder = Binder(
            title: Self.cleanTitle(title, fallback: "Untitled binder"),
            defaultLayout: layout,
            sortOrder: (existing.map(\.sortOrder).max() ?? -1) + 1
        )
        context.insert(binder)
        persist()
        return binder
    }

    func rename(_ binder: Binder, to title: String) {
        binder.title = Self.cleanTitle(title, fallback: binder.title)
        binder.touch()
        persist()
    }

    /// Deletes a binder and, by cascade, all its pages. Callers must confirm first.
    /// Leaves a tombstone so signed-in devices delete it too.
    func delete(_ binder: Binder) {
        context.insert(SyncTombstone(kind: .binder, targetID: binder.id))
        // The cascade rule alone leaves the pages behind on iOS 17.x SwiftData,
        // so delete them explicitly. The server drops them with the binder.
        for page in binder.pages { context.delete(page) }
        context.delete(binder)
        persist()
    }

    @discardableResult
    func addPage(to binder: Binder, title: String? = nil, layout: PageLayout? = nil) -> Page {
        let order = (binder.pages.map(\.sortOrder).max() ?? -1) + 1
        let page = Page(
            title: Self.cleanTitle(title ?? "", fallback: "Page \(binder.pages.count + 1)"),
            layout: layout ?? binder.pageLayout,
            sortOrder: order
        )
        context.insert(page)
        page.binder = binder
        persist()
        return page
    }

    /// A master set: one binder, pages in set order, every card wanted
    /// (PRD: Master sets). Japanese sets are their own sets, never translations.
    @discardableResult
    func createCompleteSet(
        _ set: CardSetSummary, cards: [CardRef], tier: SetTier = .standard, layout: PageLayout = .pocket9
    ) -> Binder {
        let suffix = tier == .grandMaster ? "Grand Master Set" : "Master Set"
        let binder = createBinder(title: "\(set.name) \(suffix)", layout: layout)
        addCompleteSet(set, cards: cards, tier: tier, to: binder, layout: layout)
        return binder
    }

    /// Adds a master set's pages, in set order with every card wanted, to the
    /// end of an existing binder ("Start a master set from this binder").
    func addCompleteSet(
        _ set: CardSetSummary, cards: [CardRef], tier: SetTier = .standard, to binder: Binder, layout: PageLayout = .pocket9
    ) {
        // Each card once per printing the tier collects, in set order (PRD v1.4 B).
        let ordered = tier.slots(for: cards)
        binder.languageFocusRaw = set.language.rawValue
        binder.completeSetID = set.id
        binder.completeSetCardCount = ordered.count
        binder.completeSetName = set.name
        binder.completeSetTier = tier
        binder.touch()
        let first = (binder.pages.map(\.sortOrder).max() ?? -1) + 1
        for (pageIndex, start) in stride(from: 0, to: ordered.count, by: layout.capacity).enumerated() {
            let chunk = ordered[start..<min(start + layout.capacity, ordered.count)]
            let title = chunk.count == 1
                ? chunk.first!.shortLabel
                : "\(chunk.first!.shortLabel)–\(chunk.last!.number.isEmpty ? chunk.last!.name : chunk.last!.number)"
            let page = Page(title: title, layout: layout, sortOrder: first + pageIndex)
            var grid = PageGrid(layout: layout)
            for (slot, card) in chunk.enumerated() { grid.setCard(card, at: slot) }
            page.grid = grid
            page.isSetPage = true
            context.insert(page)
            page.binder = binder
        }
        persist()
    }

    /// A custom master set (PRD v1.4 B, Pro): one binder with the picked
    /// cards in the order given, every card wanted.
    @discardableResult
    func createCustomSet(_ custom: CustomMasterSet, cards: [CardRef], layout: PageLayout = .pocket9) -> Binder {
        let binder = createBinder(title: custom.title, layout: layout)
        binder.languageFocusRaw = custom.language.rawValue
        binder.completeSetID = CustomMasterSet.binderSetID
        binder.completeSetCardCount = cards.count
        binder.completeSetName = custom.title
        binder.completeSetTier = .standard
        binder.completeSetSpeciesRaw = custom.species.joined(separator: "\n")
        for (pageIndex, start) in stride(from: 0, to: cards.count, by: layout.capacity).enumerated() {
            let page = Page(title: "Page \(pageIndex + 1)", layout: layout, sortOrder: pageIndex)
            var grid = PageGrid(layout: layout)
            for (slot, card) in cards[start..<min(start + layout.capacity, cards.count)].enumerated() {
                grid.setCard(card, at: slot)
            }
            page.grid = grid
            page.isSetPage = true
            context.insert(page)
            page.binder = binder
        }
        persist()
        return binder
    }

    /// A blank page that isn't in a binder yet (PRD v1.4 N). It syncs and
    /// can be published like any page.
    @discardableResult
    func createDraftPage(title: String = "", layout: PageLayout = .default) -> Page {
        let page = Page(title: Self.cleanTitle(title, fallback: "New page"), layout: layout)
        context.insert(page)
        persist()
        return page
    }

    /// Puts a page at the end of a binder: adds a draft, or moves a page
    /// from another binder. The same page, not a copy.
    func move(_ page: Page, to binder: Binder) {
        guard page.binder?.id != binder.id else { return }
        let order = (binder.pages.map(\.sortOrder).max() ?? -1) + 1
        // A draft's own bank cards join the binder's bank, which every page
        // there uses. A page from another binder leaves that binder's bank.
        let draftBank = page.ownBank
        page.bankData = nil
        page.isSetPage = false
        page.binder = binder
        var bank = binder.bank
        bank.absorb(draftBank)
        binder.bank = bank
        // Pages follow their binder's size; cards that don't fit go to its bank.
        page.resize(to: binder.pageLayout)
        page.sortOrder = order
        page.touch()
        persist()
    }

    /// Moves the bank of every page in a binder into the binder's bank, once,
    /// for banks made when each page had its own (before 2026-12-15).
    func moveBanksToBinders() {
        let pages = (try? context.fetch(FetchDescriptor<Page>(predicate: #Predicate { $0.bankData != nil }))) ?? []
        var moved = false
        for page in pages {
            guard let binder = page.binder else { continue }
            var bank = binder.bank
            bank.absorb(page.ownBank)
            binder.bank = bank
            page.bankData = nil
            moved = true
        }
        if moved { persist() }
    }

    /// Marks the pages of master sets made before pages knew they were part of
    /// one (2026-12-22). Runs once per device; pages added by hand, with other
    /// sets' cards or none, stay the user's own.
    func markSetPages(defaults: UserDefaults = .standard) {
        let key = "migration.setPagesMarked"
        guard !defaults.bool(forKey: key) else { return }
        let binders = (try? context.fetch(FetchDescriptor<Binder>(predicate: #Predicate { $0.completeSetID != nil }))) ?? []
        for binder in binders where !binder.pages.contains(where: \.isSetPage) {
            let setName = binder.customSetSpecies == nil ? binder.completeSetName : nil
            for page in binder.pages {
                let cards = page.grid.cards
                guard !cards.isEmpty, setName == nil || cards.allSatisfy({ $0.setName == setName }) else { continue }
                page.isSetPage = true
                page.needsSync = true
            }
        }
        persist()
        defaults.set(true, forKey: key)
    }

    /// Duplicates a page right after the original, with the same cards and
    /// states. A draft's copy is another draft.
    @discardableResult
    func duplicate(_ page: Page) -> Page? {
        guard let binder = page.binder else {
            let copy = createDraftPage(title: "\(page.title) copy", layout: page.grid.layout)
            copy.grid = page.grid.duplicated()
            persist()
            return copy
        }
        for other in binder.pages where other.sortOrder > page.sortOrder {
            other.sortOrder += 1
            other.touch()
        }
        let copy = Page(title: "\(page.title) copy", layout: page.grid.layout, sortOrder: page.sortOrder + 1)
        copy.pageDescription = page.pageDescription
        copy.tags = page.tags
        copy.grid = page.grid.duplicated()
        context.insert(copy)
        copy.binder = binder
        persist()
        return copy
    }

    func rename(_ page: Page, to title: String) {
        page.title = Self.cleanTitle(title, fallback: page.title)
        page.touch()
        persist()
    }

    func delete(_ page: Page) {
        context.insert(SyncTombstone(kind: .page, targetID: page.id))
        context.delete(page)
        persist()
    }

    /// Applies a List `.onMove` and rewrites sortOrder, marking moved items for sync.
    func reorder(_ binders: [Binder], from source: IndexSet, to destination: Int) {
        Self.reorder(binders, from: source, to: destination) { binder, order in
            guard binder.sortOrder != order else { return }
            binder.sortOrder = order
            binder.touch()
        }
        persist()
    }

    func reorder(_ pages: [Page], from source: IndexSet, to destination: Int) {
        Self.reorder(pages, from: source, to: destination) { page, order in
            guard page.sortOrder != order else { return }
            page.sortOrder = order
            page.touch()
        }
        persist()
    }

    static func reorder<Item>(_ items: [Item], from source: IndexSet, to destination: Int, setOrder: (Item, Int) -> Void) {
        var reordered = items
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, item) in reordered.enumerated() {
            setOrder(item, index)
        }
    }

    /// Writes changes now instead of waiting for autosave, so an edit (and its
    /// sync flag) survives the app being killed right after.
    func persist() {
        try? context.save()
    }

    static func cleanTitle(_ title: String, fallback: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(80))
    }
}

extension BinderStore {
    /// Capitalizes the names the app gave master set binders before 2026-12-23
    /// ("Neo Revelation master set"). Runs once per device, and only on a name
    /// that is exactly the app's own, so names the user typed stay as they are.
    /// `markSetPages` must have run: binders from another device only know
    /// their set by its pages' cards.
    func capitalizeSetTitles(defaults: UserDefaults = .standard) {
        let key = "migration.setTitlesCapitalized"
        guard !defaults.bool(forKey: key) else { return }
        let suffixes = ["master set": "Master Set", "grand master set": "Grand Master Set"]
        for binder in (try? context.fetch(FetchDescriptor<Binder>())) ?? [] where binder.title.hasSuffix(" master set") {
            let setNames = binder.completeSetName.map { [$0] }
                ?? Set(binder.pages.filter(\.isSetPage).flatMap(\.grid.cards).map(\.setName)).sorted()
            for (old, new) in suffixes {
                guard let name = setNames.first(where: { binder.title == "\($0) \(old)" }) else { continue }
                binder.title = "\(name) \(new)"
                // Not `touch()`: a newer edit from another device still wins.
                binder.needsSync = true
                break
            }
        }
        persist()
        defaults.set(true, forKey: key)
    }
}
