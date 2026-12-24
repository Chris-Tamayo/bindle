import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
@preconcurrency import Vision

/// Pocket geometry for a whole-page scan. Pure, so tests can check it
/// without Vision. Rects are in the straightened page image, top-left origin.
enum PageSplit {
    /// Each pocket's cell, row by row from the top left, with a small inset
    /// so a neighbour's edge or the sleeve seam isn't read as part of it.
    static func cells(in size: CGSize, layout: PageLayout, inset: CGFloat = 0.03) -> [CGRect] {
        let width = size.width / CGFloat(layout.columns)
        let height = size.height / CGFloat(layout.rows)
        return (0..<layout.capacity).map { index in
            let row = index / layout.columns
            let column = index % layout.columns
            let cell = CGRect(x: CGFloat(column) * width, y: CGFloat(row) * height, width: width, height: height)
            return cell.insetBy(dx: width * inset, dy: height * inset)
        }
    }

    /// Which pocket each card rectangle sits in, by its centre; the biggest
    /// rectangle wins a pocket. Rects outside the page are dropped, and so
    /// are ones bigger than a pocket: two cards side by side have the shape
    /// of one card lying down.
    static func assign(_ cards: [CGRect], in size: CGSize, layout: PageLayout) -> [Int: CGRect] {
        var byPocket: [Int: CGRect] = [:]
        let pocket = CGSize(width: size.width / CGFloat(layout.columns), height: size.height / CGFloat(layout.rows))
        for card in cards where card.width < pocket.width * 1.2 && card.height < pocket.height * 1.2 {
            let center = CGPoint(x: card.midX, y: card.midY)
            guard center.x >= 0, center.y >= 0, center.x < size.width, center.y < size.height else { continue }
            let column = min(layout.columns - 1, Int(center.x / pocket.width))
            let row = min(layout.rows - 1, Int(center.y / pocket.height))
            let index = row * layout.columns + column
            if let current = byPocket[index], current.width * current.height >= card.width * card.height { continue }
            byPocket[index] = card
        }
        return byPocket
    }

    /// The page's expected width / height: pockets hold 63 x 88 mm cards.
    static func pageAspect(_ layout: PageLayout) -> CGFloat {
        (CGFloat(layout.columns) * 63) / (CGFloat(layout.rows) * 88)
    }
}

/// One pocket cut from a page photo.
struct PocketImage: Sendable {
    let index: Int
    let image: UIImage
    /// A card-shaped rectangle was found in this pocket.
    let foundCard: Bool
}

/// A card-shaped rectangle in a photo: its corners (top left, top right,
/// bottom right, bottom left) in pixels, top-left origin.
struct FoundCard: Equatable, Sendable {
    let corners: [CGPoint]
    let box: CGRect
}

/// Splits a binder page photo into pocket images with Vision: find the cards
/// and work out the page's rows and columns from them; when too few are
/// found, straighten the page by its edges and use an even grid.
enum PageSplitter {
    /// Pockets are cut from the full photo, so the small print stays
    /// readable.
    static let cutSize: CGFloat = 4032
    /// Vision finds different cards at different sizes, so it looks at several:
    /// at one size, a photo of a screen may show too few to place the page.
    static let searchSizes: [CGFloat] = [1000, 1400, 2000, 2800, 4032]

    static func split(_ photo: UIImage, layout: PageLayout) async -> [PocketImage] {
        await Task.detached(priority: .utility) {
            let upright = CardRecognizer.normalized(photo, longest: cutSize)
            return byCards(upright, layout: layout) ?? byPage(upright, layout: layout)
        }.value
    }

    /// Each pocket by the lattice the found cards make; nil without one.
    static func byCards(_ photo: UIImage, layout: PageLayout) -> [PocketImage]? {
        guard let full = photo.cgImage else { return nil }
        let size = CGSize(width: full.width, height: full.height)
        let longest = max(size.width, size.height)
        let found = searchSizes.filter { $0 <= max(longest, searchSizes[0]) }.flatMap { cards(in: photo, longest: $0, size: size) }
        guard let lattice = PocketLattice.fit(found.map(\.box), in: size, layout: layout) else { return nil }
        let input = CIImage(cgImage: full)
        let context = CIContext()
        return (0..<layout.capacity).map { index in
            // A rectangle that lost an edge would cut the card: then the page's own spacing is better.
            let card = found.filter { lattice.offset(of: $0.box, pocket: index) < lattice.card.width * 0.1 }
                .min { lattice.offset(of: $0.box, pocket: index) < lattice.offset(of: $1.box, pocket: index) }
            let image = cut(card?.corners ?? lattice.corners(of: index), from: input, context: context)
            return PocketImage(index: index, image: image ?? UIImage(), foundCard: card != nil)
        }
    }

    /// The part of the photo between four corners, straightened.
    private static func cut(_ corners: [CGPoint], from input: CIImage, context: CIContext) -> UIImage? {
        let height = input.extent.height
        let flipped = corners.map { CGPoint(x: $0.x, y: height - $0.y) }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = flipped[0]
        filter.topRight = flipped[1]
        filter.bottomRight = flipped[2]
        filter.bottomLeft = flipped[3]
        guard let output = filter.outputImage else { return nil }
        return context.createCGImage(output, from: output.extent).map { UIImage(cgImage: $0) }
    }

    /// The page by its own edges, cut into an even grid.
    private static func byPage(_ photo: UIImage, layout: PageLayout) -> [PocketImage] {
        let page = straightenedPage(photo, layout: layout)
        if let pockets = byCards(page, layout: layout) { return pockets }
        guard let cgImage = page.cgImage else { return [] }
        let size = CGSize(width: cgImage.width, height: cgImage.height)
        let cards = PageSplit.assign(cards(in: page, longest: 2000, size: size).map(\.box), in: size, layout: layout)
        let cells = PageSplit.cells(in: size, layout: layout)
        return cells.enumerated().map { index, cell in
            let rect = cards[index] ?? cell
            let image = cgImage.cropping(to: rect.integral).map { UIImage(cgImage: $0) } ?? page
            return PocketImage(index: index, image: image, foundCard: cards[index] != nil)
        }
    }

    /// The page straightened out of the photo, or the photo itself when no
    /// page-shaped rectangle is found (a tight crop).
    static func straightenedPage(_ image: UIImage, layout: PageLayout) -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        let aspect = Float(PageSplit.pageAspect(layout))
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = max(0.3, min(aspect, 1 / aspect) - 0.2)
        request.maximumAspectRatio = 1
        request.minimumSize = 0.5
        request.minimumConfidence = 0.6
        request.quadratureTolerance = 20
        request.maximumObservations = 3
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        guard let page = (request.results ?? []).max(by: { area($0) < area($1) }), area(page) > 0.35 else { return image }
        let input = CIImage(cgImage: cgImage)
        let size = input.extent.size
        func point(_ normalized: CGPoint) -> CGPoint {
            CGPoint(x: normalized.x * size.width, y: normalized.y * size.height)
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = point(page.topLeft)
        filter.topRight = point(page.topRight)
        filter.bottomLeft = point(page.bottomLeft)
        filter.bottomRight = point(page.bottomRight)
        guard let output = filter.outputImage,
              let straight = CIContext().createCGImage(output, from: output.extent) else { return image }
        return UIImage(cgImage: straight)
    }

    /// Card-shaped rectangles in the photo, looked for in a copy `longest`
    /// pixels long and given in pixels of `size`. Generous, since the lattice
    /// throws out what isn't a card.
    static func cards(in photo: UIImage, longest: CGFloat, size: CGSize) -> [FoundCard] {
        guard let cgImage = CardRecognizer.normalized(photo, longest: longest).cgImage else { return [] }
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.6
        request.maximumAspectRatio = 0.82
        request.minimumSize = 0.1
        request.minimumConfidence = 0.3
        request.quadratureTolerance = 15
        request.maximumObservations = 60
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        let width = size.width, height = size.height
        return (request.results ?? []).map { found in
            let box = found.boundingBox
            return FoundCard(
                corners: [found.topLeft, found.topRight, found.bottomRight, found.bottomLeft]
                    .map { CGPoint(x: $0.x * width, y: (1 - $0.y) * height) },
                box: CGRect(x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height))
        }
    }

    private static func area(_ rectangle: VNRectangleObservation) -> CGFloat {
        rectangle.boundingBox.width * rectangle.boundingBox.height
    }
}
