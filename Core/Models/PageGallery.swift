import Foundation

/// The Binders tab's Pages view (PRD v1.4 N): every page the user has,
/// across binders plus drafts, as one flat gallery. Pure rules for tests.
enum PageGallery {
    /// A page as the gallery needs it.
    struct Item: Identifiable, Hashable, Sendable {
        let id: UUID
        let title: String
        /// Nil for a draft that isn't in a binder yet.
        let binderTitle: String?
        let binderOrder: Int
        let pageOrder: Int
        let grid: PageGrid
        let updatedAt: Date
        /// Laid out by a master set, not by you.
        var isSetPage = false

        var isDraft: Bool { binderTitle == nil }
        /// "Draft", or the binder's name.
        var placeLabel: String { binderTitle ?? "Draft" }
        /// "EN + JP" on a page that mixes both, nil otherwise.
        var mixedLanguageLabel: String? {
            let languages = Set(grid.cards.map(\.language))
            return languages.count > 1 ? CardLanguage.label(for: languages) : nil
        }
    }

    enum Sort: String, CaseIterable, Identifiable, Sendable {
        case recent, binder, complete

        var id: String { rawValue }
        var title: String {
            switch self {
            case .recent: "Most recent"
            case .binder: "By binder"
            case .complete: "Most complete"
            }
        }
    }

    struct Filter: Equatable, Sendable {
        var text = ""
        /// Pages with at least one card in this language; nil shows all.
        var language: CardLanguage?
        var setName: String?
        var kind: PageKindFilter = .all

        var isActive: Bool { !text.isEmpty || language != nil || setName != nil || kind != .all }
    }

    static func apply(_ items: [Item], filter: Filter, sort: Sort) -> [Item] {
        sorted(items.filter { matches($0, filter) }, by: sort)
    }

    /// Text matches the page title or any card name on it.
    static func matches(_ item: Item, _ filter: Filter) -> Bool {
        guard filter.kind.includes(isSetPage: item.isSetPage) else { return false }
        let cards = item.grid.cards
        if let language = filter.language, !cards.contains(where: { $0.language == language }) { return false }
        if let setName = filter.setName, !cards.contains(where: { $0.setName == setName }) { return false }
        let text = filter.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return true }
        return SearchNormalizer.matches(text, in: item.title)
            || cards.contains { SearchNormalizer.matches(text, in: $0.name) }
    }

    static func sorted(_ items: [Item], by sort: Sort) -> [Item] {
        items.sorted { (lhs: Item, rhs: Item) -> Bool in
            switch sort {
            case .recent:
                return lhs.updatedAt > rhs.updatedAt
            case .binder:
                // Drafts first, then binders in their order, pages in theirs.
                let left = (lhs.isDraft ? -1 : lhs.binderOrder, lhs.pageOrder)
                let right = (rhs.isDraft ? -1 : rhs.binderOrder, rhs.pageOrder)
                return left == right ? lhs.updatedAt > rhs.updatedAt : left < right
            case .complete:
                let left = lhs.grid.progress.fractionOfPage
                let right = rhs.grid.progress.fractionOfPage
                return left == right ? lhs.updatedAt > rhs.updatedAt : left > right
            }
        }
    }

    /// Set names used on any page, for the set filter.
    static func setNames(_ items: [Item]) -> [String] {
        Array(Set(items.flatMap { $0.grid.cards.map(\.setName) })).sorted()
    }
}
