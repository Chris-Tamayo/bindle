import Foundation

/// A binder's pages the way a real binder opens: page 1 on its own, then the
/// two-page spreads 2|3, 4|5 and so on. Pure rules for tests.
enum BinderSpreads {
    enum Side: Hashable, Sendable {
        /// A page, by its index in the binder's order (0 is page 1).
        case page(Int)
        /// The Add page tile, in the next free spot.
        case addPage
        /// Nothing: the right of the last spread when the pages run out.
        case blank
    }

    struct Spread: Identifiable, Hashable, Sendable {
        let id: Int
        let left: Side
        /// Nil for the first page, which has nothing beside it.
        let right: Side?
    }

    /// Every spread for `pageCount` pages, with Add page after the last page
    /// when `canAdd`.
    static func spreads(pageCount: Int, canAdd: Bool) -> [Spread] {
        var sides = (0..<max(pageCount, 0)).map(Side.page)
        if canAdd { sides.append(.addPage) }
        guard let first = sides.first else { return [] }
        return [Spread(id: 0, left: first, right: nil)] + stride(from: 1, to: sides.count, by: 2).map {
            Spread(id: ($0 + 1) / 2, left: sides[$0], right: $0 + 1 < sides.count ? sides[$0 + 1] : .blank)
        }
    }
}
