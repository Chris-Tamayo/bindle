import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
@preconcurrency import Vision

/// What the scanner saw: the card cut out of the photo and the text on it.
struct CardPhotoReading: Sendable {
    /// The card, straightened and cropped when its edges were found, else the whole photo.
    let card: UIImage
    let reading: ScanReading
    let foundEdges: Bool
}

/// On-device card recognition with Vision: find the card's edges, straighten
/// it, read its text, and compare its picture with catalog thumbnails. Runs
/// entirely on the phone, so scans cost nothing and need no account.
enum CardRecognizer {
    /// A Pokémon card is 63 x 88 mm.
    static let cardAspect: Float = 63 / 88

    static func read(_ image: UIImage) async -> CardPhotoReading {
        await Task.detached(priority: .userInitiated) {
            let upright = normalized(image)
            let (card, foundEdges) = cropCard(upright)
            return CardPhotoReading(card: card, reading: readCard(card), foundEdges: foundEdges)
        }.value
    }

    // MARK: Card edges

    /// The card straightened out of the photo, or the photo itself when no
    /// card-shaped rectangle is found (a tight crop, a screenshot).
    static func cropCard(_ image: UIImage) -> (UIImage, Bool) {
        guard let cgImage = image.cgImage else { return (image, false) }
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.55
        request.maximumAspectRatio = 0.85
        request.minimumSize = 0.3
        request.minimumConfidence = 0.6
        request.quadratureTolerance = 20
        request.maximumObservations = 4
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        // The biggest card-shaped rectangle: the card, not its art box.
        guard let rectangle = (request.results ?? []).max(by: { area($0) < area($1) }), area(rectangle) > 0.08 else {
            return (image, false)
        }
        let input = CIImage(cgImage: cgImage)
        let size = input.extent.size
        func point(_ normalized: CGPoint) -> CGPoint {
            CGPoint(x: normalized.x * size.width, y: normalized.y * size.height)
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = point(rectangle.topLeft)
        filter.topRight = point(rectangle.topRight)
        filter.bottomLeft = point(rectangle.bottomLeft)
        filter.bottomRight = point(rectangle.bottomRight)
        guard let output = filter.outputImage,
              let cropped = CIContext().createCGImage(output, from: output.extent) else { return (image, false) }
        var card = UIImage(cgImage: cropped)
        // A card photographed sideways: turn it upright (portrait).
        if card.size.width > card.size.height, let turned = rotated(card) { card = turned }
        return (card, true)
    }

    private static func area(_ rectangle: VNRectangleObservation) -> CGFloat {
        rectangle.boundingBox.width * rectangle.boundingBox.height
    }

    // MARK: Text

    /// The name and number on a straightened card. When the name isn't one
    /// that's on a card, a softened copy gets a second try: photos of a screen
    /// have fine stripes that break up the letters.
    static func readCard(_ card: UIImage) -> ScanReading {
        var reading = readText(card)
        guard reading.number == nil, let strip = bottomStrip(card) else { return reading }
        // The strip is the bottom of the card, so its lines go back there.
        let lines = recognizeText(strip, languages: ["en-US", "ja-JP"]).map { line in
            OCRLine(line.text, box: CGRect(x: line.box.minX, y: 1 - stripHeight * (1 - line.box.minY),
                                           width: line.box.width, height: line.box.height * stripHeight))
        }
        let japanese = reading.language == .ja
        guard let found = ScanTextParser.number(in: lines, japanese: japanese) else { return reading }
        reading.number = found.number
        reading.total = found.total
        if japanese { reading.setCode = reading.setCode ?? ScanTextParser.setCode(in: lines) }
        return reading
    }

    /// How much of the card's height the collector number is looked for in.
    private static let stripHeight = 0.13

    /// The bottom of the card, enlarged: in a page photo the collector number
    /// is too small to be noticed on the whole card, promos' most of all.
    private static func bottomStrip(_ card: UIImage) -> UIImage? {
        guard let cgImage = card.cgImage else { return nil }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        let strip = CGRect(x: 0, y: (height * (1 - stripHeight)).rounded(), width: width, height: (height * stripHeight).rounded(.down))
        guard let cut = cgImage.cropping(to: strip) else { return nil }
        let scale = max(1, 1800 / width)
        let enlarged = CIImage(cgImage: cut).applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale])
        return CIContext().createCGImage(enlarged, from: enlarged.extent.integral).map { UIImage(cgImage: $0) }
    }

    private static func readText(_ card: UIImage) -> ScanReading {
        let reading = ScanTextParser.parse(recognizeText(card))
        guard !CardNames.shared.knows(reading.name ?? ""), let soft = softened(card) else { return reading }
        var second = ScanTextParser.parse(recognizeText(soft))
        guard let name = second.name, reading.name == nil || CardNames.shared.knows(name) else { return reading }
        if let number = reading.number, reading.language == second.language || second.number == nil {
            second.number = number
            second.total = reading.total
        }
        second.setCode = second.language == .ja ? reading.setCode ?? second.setCode : nil
        return second
    }

    /// Blurred just enough to lose a screen's stripes, not the letters: about
    /// 2 pixels on a card 700 wide.
    static func softened(_ image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let input = CIImage(cgImage: cgImage)
        let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: Double(cgImage.width) * 0.0028).cropped(to: input.extent)
        return CIContext().createCGImage(blurred, from: input.extent).map { UIImage(cgImage: $0) }
    }

    /// Every line of text, English and Japanese, top-left origin. Vision only
    /// reads Japanese when it's asked for first, and reads English and small
    /// numbers better the other way round, so a card can take both.
    static func recognizeText(_ image: UIImage) -> [OCRLine] {
        let japanese = recognizeText(image, languages: ["ja-JP", "en-US"])
        guard ScanTextParser.looksJapanese(japanese) else { return recognizeText(image, languages: ["en-US", "ja-JP"]) }
        let reading = ScanTextParser.parse(japanese)
        guard reading.number == nil || reading.printedSet == nil else { return japanese }
        return japanese + ScanTextParser.bottomLines(recognizeText(image, languages: ["en-US", "ja-JP"]))
    }

    private static func recognizeText(_ image: UIImage, languages: [String]) -> [OCRLine] {
        guard let cgImage = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        // Names are proper nouns: correction turns "Gengar" into "Gender".
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox
            return OCRLine(text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
    }

    // MARK: Picture comparison

    /// Vision's feature print of an image, for comparing pictures.
    static func featurePrint(_ image: UIImage) -> VNFeaturePrintObservation? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNGenerateImageFeaturePrintRequest()
        request.imageCropAndScaleOption = .scaleFill
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        return request.results?.first
    }

    /// Distance from the scanned card to each candidate's catalog picture, as
    /// photographed or softened, whichever is closer.
    /// Candidates whose picture can't be loaded are left out.
    static func imageDistances(from scan: UIImage, to cards: [CardRef],
                               load: @escaping @Sendable (URL) async -> UIImage?) async -> [String: Float] {
        let thumbnails = await withTaskGroup(of: (String, UIImage)?.self) { group in
            for card in cards {
                guard let url = card.thumbnailURL else { continue }
                group.addTask { await load(url).map { (card.id, $0) } }
            }
            var loaded: [(String, UIImage)] = []
            for await case let thumbnail? in group { loaded.append(thumbnail) }
            return loaded
        }
        guard !thumbnails.isEmpty else { return [:] }
        let pictures = thumbnails
        return await Task.detached(priority: .userInitiated) { () -> [String: Float] in
            let photo = normalized(scan)
            let scanPrints = [photo, softened(photo)].compactMap { $0.flatMap(featurePrint) }
            var distances: [String: Float] = [:]
            for (id, thumbnail) in pictures {
                guard let print = featurePrint(normalized(thumbnail)) else { continue }
                distances[id] = scanPrints.compactMap { scanPrint in
                    var value: Float = 0
                    return (try? scanPrint.computeDistance(&value, to: print)) == nil ? nil : value
                }.min()
            }
            return distances
        }.value
    }

    // MARK: Image helpers

    /// Redrawn upright, so Vision and Core Image see the pixels the way they show.
    static func normalized(_ image: UIImage, longest limit: CGFloat = 2000) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard image.imageOrientation != .up || longest > limit || image.cgImage == nil else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Big enough to read the small collector number, small enough to be quick.
        let scale = min(1, limit / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func rotated(_ image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        return normalized(UIImage(cgImage: cgImage, scale: 1, orientation: .right))
    }
}
