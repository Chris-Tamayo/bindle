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

/// Splits a binder page photo into pocket images with Vision: straighten the
/// page when its edges are found, find card rectangles and give each its
/// pocket, and fall back to the even grid for pockets without one.
enum PageSplitter {
    static func split(_ photo: UIImage, layout: PageLayout) async -> [PocketImage] {
        await Task.detached(priority: .utility) {
            let page = straightenedPage(CardRecognizer.normalized(photo), layout: layout)
            guard let cgImage = page.cgImage else { return [] }
            let size = CGSize(width: cgImage.width, height: cgImage.height)
            let cards = PageSplit.assign(cardRects(in: cgImage), in: size, layout: layout)
            let cells = PageSplit.cells(in: size, layout: layout)
            return cells.enumerated().map { index, cell in
                let rect = cards[index] ?? cell
                let image = cgImage.cropping(to: rect.integral).map { UIImage(cgImage: $0) } ?? page
                return PocketImage(index: index, image: image, foundCard: cards[index] != nil)
            }
        }.value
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

    /// Card-shaped rectangles on the page, top-left origin, in pixels.
    static func cardRects(in cgImage: CGImage) -> [CGRect] {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.6
        request.maximumAspectRatio = 0.8
        request.minimumSize = 0.15
        request.minimumConfidence = 0.5
        request.quadratureTolerance = 15
        request.maximumObservations = 16
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        return (request.results ?? []).map { observation in
            let box = observation.boundingBox
            return CGRect(x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height)
        }
    }

    private static func area(_ rectangle: VNRectangleObservation) -> CGFloat {
        rectangle.boundingBox.width * rectangle.boundingBox.height
    }
}
