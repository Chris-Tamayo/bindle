import Foundation

extension Binder {
    /// Made as a master set, so it lists under "Master sets": its first page
    /// is a set page. A set added to a binder that already had pages goes after
    /// them, so that binder stays with your own. The page mark syncs; the
    /// binder's set details don't, so every device sorts it the same way.
    var isMasterSetBinder: Bool { orderedPages.first?.isSetPage ?? false }

    /// The set a master set's card bank is limited to (Chris, 2026-12-23). Nil
    /// for your own binders, and for a set with pages of your own beside it,
    /// since every page in a binder shares the bank.
    var bankScope: BinderDashboard.SetScope? {
        guard !pages.isEmpty, pages.allSatisfy(\.isSetPage) else { return nil }
        if let scope = setScope, scope.name != nil || scope.species != nil { return scope }
        // From another device, or made before sets kept their name: its cards say which set.
        let cards = pages.flatMap(\.grid.cards)
        guard let first = cards.first,
              cards.allSatisfy({ $0.setName == first.setName && $0.language == first.language }) else { return nil }
        return .init(name: first.setName, language: first.language, tier: .standard)
    }
}

extension BinderDashboard.SetScope {
    /// "Jungle (EN)", or "Eevee family" for a custom set.
    var label: String {
        let name = name ?? "this set"
        return species == nil ? "\(name) (\(language.shortLabel))" : name
    }
}
