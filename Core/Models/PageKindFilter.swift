import Foundation

/// Which wanted cards the Wishlist shows (Chris, 2026-12-24): those on pages
/// you designed, on pages a master set laid out, or both. A page of your
/// own beside a master set is still one you created.
enum PageKindFilter: String, CaseIterable, Identifiable, Sendable {
    case created, masterSets, all

    var id: String { rawValue }
    var title: String {
        switch self {
        case .created: "My designs"
        case .masterSets: "Master sets"
        case .all: "All"
        }
    }

    func includes(isSetPage: Bool) -> Bool {
        switch self {
        case .created: !isSetPage
        case .masterSets: isSetPage
        case .all: true
        }
    }

    /// Whether there is anything to choose between: some of both kinds.
    static func isNeeded(hasCreated: Bool, hasSetPages: Bool) -> Bool { hasCreated && hasSetPages }
}
