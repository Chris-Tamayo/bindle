import CoreGraphics
import Foundation

/// Where a page's pockets are in a photo, worked out from the cards found on
/// it: cards in a binder sit in even rows and columns, so a few of them give
/// away the rest, whatever is around the page (a table, a screen, a binder's
/// edge). Pure, so tests can check it without Vision. Top-left origin.
struct PocketLattice: Equatable {
    /// The centre of the first pocket, and the steps to the next column and row.
    var origin: CGPoint
    var across: CGVector
    var down: CGVector
    var card: CGSize
    let layout: PageLayout

    /// A pocket's middle, by its number in reading order.
    func center(of index: Int) -> CGPoint {
        center(column: Double(index % layout.columns), row: Double(index / layout.columns))
    }

    /// The card-sized corners of a pocket: top left, top right, bottom right,
    /// bottom left, tilted as the page is.
    func corners(of index: Int) -> [CGPoint] {
        let middle = center(of: index)
        // Half a card along each direction of the page, a touch more so a border isn't lost.
        let right = Self.scaled(across, to: card.width * 0.51)
        let lower = Self.scaled(down, to: card.height * 0.51)
        let sides: [(x: CGFloat, y: CGFloat)] = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        return sides.map { side in
            let x: CGFloat = middle.x + side.x * right.dx + side.y * lower.dx
            let y: CGFloat = middle.y + side.x * right.dy + side.y * lower.dy
            return CGPoint(x: x, y: y)
        }
    }

    /// Whether a rectangle is the card in a pocket, not its art box or a neighbour.
    func fits(_ rect: CGRect, pocket index: Int) -> Bool {
        let middle = center(of: index)
        return hypot(rect.midX - middle.x, rect.midY - middle.y) < card.width * 0.15
            && abs(rect.width / card.width - 1) < 0.12 && abs(rect.height / card.height - 1) < 0.12
    }

    // MARK: Fitting

    /// A rectangle's place counted from another one.
    private struct Cell: Hashable {
        let column: Int
        let row: Int
    }

    /// The lattice most of `rects` agree on; nil when too few do. Art boxes,
    /// two cards taken for one and things around the page don't fit it.
    static func fit(_ found: [CGRect], in size: CGSize, layout: PageLayout) -> PocketLattice? {
        let rects = merged(found)
        var best: (cells: [Cell: CGRect], score: Double)?
        for seed in rects where seed.height > seed.width {
            let alike = rects.filter {
                abs($0.width / seed.width - 1) < 0.15 && abs($0.height / seed.height - 1) < 0.15
            }
            // From cards that touch to the wide pockets of side-loading pages.
            for wide in stride(from: 1.0, through: 1.3, by: 0.03) {
                for tall in stride(from: 1.0, through: 1.3, by: 0.03) {
                    let step = CGSize(width: seed.width * wide, height: seed.height * tall)
                    let found = cells(alike, from: seed, step: step, layout: layout)
                    if found.score > best?.score ?? 0 { best = found }
                }
            }
        }
        guard let cells = best?.cells, isEnough(Set(cells.keys), layout: layout) else { return nil }
        let first = lattice(through: cells.map { ($0.key, $0.value) }, layout: layout).placed(over: Set(cells.keys), in: size)
        // Again with everything that sits on a pocket, so one loose edge doesn't shift the page.
        let onPockets = rects.compactMap { rect in
            (0..<layout.capacity).first { first.fits(rect, pocket: $0) }
                .map { (cell: Cell(column: $0 % layout.columns, row: $0 / layout.columns), rect: rect) }
        }
        return isEnough(Set(onPockets.map(\.cell)), layout: layout) ? lattice(through: onPockets, layout: layout) : first
    }

    /// The same card found several times, at different sizes of the photo, as
    /// one: the middle of what was found.
    static func merged(_ rects: [CGRect]) -> [CGRect] {
        var groups: [[CGRect]] = []
        for rect in rects {
            let same = groups.firstIndex { group in
                let other = group[0]
                return abs(rect.midX - other.midX) < other.width * 0.05 && abs(rect.midY - other.midY) < other.width * 0.05
                    && abs(rect.width / other.width - 1) < 0.06 && abs(rect.height / other.height - 1) < 0.06
            }
            if let same { groups[same].append(rect) } else { groups.append([rect]) }
        }
        return groups.map { group in
            let size = CGSize(width: median(group.map(\.width)), height: median(group.map(\.height)))
            return CGRect(x: median(group.map(\.midX)) - size.width / 2, y: median(group.map(\.midY)) - size.height / 2,
                          width: size.width, height: size.height)
        }
    }

    /// How far a rectangle is from a pocket's place and size; less is better.
    func offset(of rect: CGRect, pocket index: Int) -> CGFloat {
        let middle = center(of: index)
        return hypot(rect.midX - middle.x, rect.midY - middle.y) + abs(rect.width - card.width) + abs(rect.height - card.height)
    }

    /// The rectangles that fall on even steps from `seed`, and how well: each
    /// one counts, less for being off its spot, and bigger ones win ties.
    private static func cells(_ rects: [CGRect], from seed: CGRect, step: CGSize,
                              layout: PageLayout) -> (cells: [Cell: CGRect], score: Double) {
        var cells: [Cell: (rect: CGRect, miss: Double)] = [:]
        for rect in rects {
            let x = Double((rect.midX - seed.midX) / step.width)
            let y = Double((rect.midY - seed.midY) / step.height)
            let cell = Cell(column: Int(x.rounded()), row: Int(y.rounded()))
            guard abs(cell.column) < layout.columns, abs(cell.row) < layout.rows else { continue }
            let miss = max(abs(x - x.rounded()), abs(y - y.rounded()))
            // A slightly tilted page drifts with distance.
            guard miss < 0.1 + 0.03 * Double(abs(cell.column) + abs(cell.row)) else { continue }
            if let current = cells[cell], current.miss <= miss { continue }
            cells[cell] = (rect, miss)
        }
        let score = cells.values.reduce(0) { $0 + 1 - $1.miss } + Double(seed.width * seed.height).squareRoot() / 100_000
        return (cells.mapValues(\.rect), score)
    }

    /// Two cards in different rows and columns, or three anywhere, show the
    /// spacing; fewer could be anything.
    private static func isEnough(_ cells: Set<Cell>, layout: PageLayout) -> Bool {
        let spread = Set(cells.map(\.column)).count > 1 && Set(cells.map(\.row)).count > 1
        return cells.count >= (spread ? 2 : 3)
    }

    private static func lattice(through cells: [(cell: Cell, rect: CGRect)], layout: PageLayout) -> PocketLattice {
        let card = CGSize(width: median(cells.map(\.rect.width)), height: median(cells.map(\.rect.height)))
        let columns = Line(through: cells.map { ($0.cell, $0.rect.midX) }, usualAcross: Double(card.width) * 1.06, usualDown: 0)
        let rows = Line(through: cells.map { ($0.cell, $0.rect.midY) }, usualAcross: 0, usualDown: Double(card.height) * 1.04)
        let across = CGVector(dx: columns.across, dy: rows.across)
        let down = CGVector(dx: columns.down, dy: rows.down)
        return PocketLattice(origin: CGPoint(x: columns.start, y: rows.start), across: across, down: down, card: card, layout: layout)
    }

    /// The cards found may be only part of the page: of the places the page
    /// could be, the one with the most found cards on it, then the most of it
    /// in the photo, then the most centred.
    private func placed(over cells: Set<Cell>, in size: CGSize) -> PocketLattice {
        let photo = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        var best = (lattice: self, score: -Double.infinity)
        for column in (1 - layout.columns)..<layout.columns {
            for row in (1 - layout.rows)..<layout.rows {
                var lattice = self
                lattice.origin = center(column: Double(column), row: Double(row))
                let onPage = cells.filter { cell in
                    cell.column >= column && cell.column < column + layout.columns && cell.row >= row && cell.row < row + layout.rows
                }.count
                let inPhoto = (0..<layout.capacity).filter { photo.contains(lattice.center(of: $0)) }.count
                let middle = lattice.center(column: Double(layout.columns - 1) / 2, row: Double(layout.rows - 1) / 2)
                let offCentre = hypot(middle.x - size.width / 2, middle.y - size.height / 2) / hypot(size.width, size.height)
                let score = Double(onPage * 1000 + inPhoto * 10) - Double(offCentre)
                if score > best.score { best = (lattice, score) }
            }
        }
        return best.lattice
    }

    /// One coordinate of the lattice: `value = start + column * across + row * down`.
    private struct Line {
        var start = 0.0
        var across: Double
        var down: Double

        /// Least squares through the found cards' middles. A direction with
        /// only one column or row keeps the usual step it was given.
        init(through points: [(cell: Cell, value: CGFloat)], usualAcross: Double, usualDown: Double) {
            across = usualAcross
            down = usualDown
            func mean(_ part: (Double, Double, Double) -> Double) -> Double {
                points.reduce(0) { $0 + part(Double($1.cell.column), Double($1.cell.row), Double($1.value)) } / Double(points.count)
            }
            let column = mean { x, _, _ in x }
            let row = mean { _, y, _ in y }
            let value = mean { _, _, value in value }
            let columnSpread = mean { x, _, _ in (x - column) * (x - column) }
            let rowSpread = mean { _, y, _ in (y - row) * (y - row) }
            let both = mean { x, y, _ in (x - column) * (y - row) }
            let byColumn = mean { x, _, found in (x - column) * (found - value) }
            let byRow = mean { _, y, found in (y - row) * (found - value) }
            let determinant = columnSpread * rowSpread - both * both
            if determinant > 0.001 {
                across = (byColumn * rowSpread - byRow * both) / determinant
                down = (byRow * columnSpread - byColumn * both) / determinant
            } else if columnSpread > 0, rowSpread > 0 {
                // Two cards corner to corner: the page is taken as straight.
                if usualAcross > 0 { across = byColumn / columnSpread } else { down = byRow / rowSpread }
            } else if columnSpread > 0 {
                across = byColumn / columnSpread
            } else if rowSpread > 0 {
                down = byRow / rowSpread
            }
            start = value - column * across - row * down
        }
    }

    // MARK: Helpers

    private func center(column: Double, row: Double) -> CGPoint {
        CGPoint(x: origin.x + column * across.dx + row * down.dx, y: origin.y + column * across.dy + row * down.dy)
    }

    private static func scaled(_ vector: CGVector, to length: CGFloat) -> CGVector {
        let current = max(hypot(vector.dx, vector.dy), 0.001)
        return CGVector(dx: vector.dx / current * length, dy: vector.dy / current * length)
    }

    private static func median(_ values: [CGFloat]) -> CGFloat {
        values.sorted()[values.count / 2]
    }
}
