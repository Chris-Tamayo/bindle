import Foundation

/// A binder's pages as two-page spreads, the way a real binder opens: the
/// inside cover on the left with page 1 on the right, then 2|3, 4|5 and so
/// on. Pure rules for tests.
enum BinderSpreads {
    enum Side: Hashable, Sendable {
        /// The blank inside of the front cover, beside page 1.
        case insideCover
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
        let right: Side
    }

    /// Every spread for `pageCount` pages, with Add page after the last page
    /// when `canAdd`.
    static func spreads(pageCount: Int, canAdd: Bool) -> [Spread] {
        var sides: [Side] = [.insideCover] + (0..<max(pageCount, 0)).map(Side.page)
        if canAdd { sides.append(.addPage) }
        if sides.count.isMultiple(of: 2) == false { sides.append(.blank) }
        return stride(from: 0, to: sides.count, by: 2).map {
            Spread(id: $0 / 2, left: sides[$0], right: sides[$0 + 1])
        }
    }
}
