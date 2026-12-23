// Runs the scanner's text reading on real card pictures, on a Mac.
// The pictures are downloaded from the catalog and roughed up like photos
// (tilt, blur, glare, small pocket size); nothing is saved or uploaded.
// Run it with scripts/scan-check.sh.
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Vision

extension CardRef { var variantLabel: String? { nil } }

let context = CIContext()

func download(_ base: String) async -> CIImage? {
    guard let url = CardRef.imageURL(base: base, quality: "high"),
          let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
    return CIImage(data: data)
}

/// The picture as a photo might show it.
func photo(_ image: CIImage, _ look: String) -> CGImage? {
    var result = image
    let size = image.extent.size
    if look != "clean" {
        let tilt = CIFilter.perspectiveTransform()
        tilt.inputImage = image
        tilt.topLeft = CGPoint(x: size.width * 0.02, y: size.height * 0.985)
        tilt.topRight = CGPoint(x: size.width, y: size.height)
        tilt.bottomLeft = CGPoint(x: 0, y: 0)
        tilt.bottomRight = CGPoint(x: size.width * 0.985, y: size.height * 0.015)
        result = tilt.outputImage ?? result
        result = result.applyingGaussianBlur(sigma: 1).cropped(to: image.extent)
        let glare = CIFilter.radialGradient()
        glare.center = CGPoint(x: size.width * 0.7, y: size.height * 0.6)
        glare.radius0 = 10
        glare.radius1 = Float(size.width * 0.45)
        glare.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 0.6)
        glare.color1 = CIColor(red: 1, green: 1, blue: 1, alpha: 0)
        if let spot = glare.outputImage { result = spot.cropped(to: image.extent).composited(over: result) }
    }
    if look == "pocket" {
        // One pocket of a nine-pocket page shot at 2000 px: about 460 px wide.
        let scale = 460 / size.width
        result = result.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }
    return context.createCGImage(result, from: result.extent.integral)
}

func lines(_ image: CGImage, _ languages: [String]) -> [OCRLine] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = languages
    request.usesLanguageCorrection = false
    try? VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { found in
        guard let text = found.topCandidates(1).first?.string else { return nil }
        let box = found.boundingBox
        return OCRLine(text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
    }
}

func featurePrint(_ image: CGImage) -> VNFeaturePrintObservation? {
    let request = VNGenerateImageFeaturePrintRequest()
    request.imageCropAndScaleOption = .scaleFill
    try? VNImageRequestHandler(cgImage: image).perform([request])
    return request.results?.first
}

func distance(_ one: CGImage?, _ other: CGImage?) -> Float? {
    guard let one, let other, let first = featurePrint(one), let second = featurePrint(other) else { return nil }
    var value: Float = 0
    return (try? first.computeDistance(&value, to: second)) == nil ? nil : value
}

/// As CardRecognizer.recognizeText in the app.
func cardLines(_ image: CGImage) -> [OCRLine] {
    let japanese = lines(image, ["ja-JP", "en-US"])
    guard ScanTextParser.looksJapanese(japanese) else { return lines(image, ["en-US", "ja-JP"]) }
    let reading = ScanTextParser.parse(japanese)
    guard reading.number == nil || reading.printedSet == nil else { return japanese }
    return japanese + ScanTextParser.bottomLines(lines(image, ["en-US", "ja-JP"]))
}

/// As ScanLookup in the app, without the picture comparison.
func lookUp(_ reading: ScanReading, _ catalog: SupabaseCardCatalog) async -> [ScanCandidate]? {
    var found: [CardRef] = []
    for request in ScanMatcher.requests(for: reading) {
        guard let cards = try? await catalog.search(request) else { count("lookup", "failed"); return nil }
        found += cards
        if !found.isEmpty, request.query.contains(" ") { break }
    }
    return ScanVersions.plainFirst(ScanMatcher.rank(found, for: reading))
}

/// Read only: the same search the app makes.
let catalog = CommandLine.arguments.contains("--live")
    ? SupabaseCardCatalog(baseURL: URL(string: "https://api.mybinder.tamago.studio")!, anonKey: "mybinder") : nil
let rows = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n").dropFirst()
    .map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
var tally: [String: [String: Int]] = [:]
func count(_ key: String, _ what: String) { tally[key, default: [:]][what, default: 0] += 1 }
var examples: [String] = []

for row in rows where row[0] == "read" {
    guard let picture = await download(row[1]) else { count("download", "failed"); continue }
    for look in ["clean", "photo", "pocket"] {
        guard let image = photo(picture, look) else { continue }
        let found = cardLines(image)
        let reading = ScanTextParser.parse(found)
        let score = reading.name.map { ScanText.hasJapanese(row[2]) ? ScanMatcher.japaneseNameScore(row[2], $0) : ScanMatcher.nameScore(row[2], $0) } ?? -1
        let number = reading.number.map { ScanText.numberKey($0) == ScanText.numberKey(row[3]) } ?? false
        let code = reading.printedSet.map { ScanMatcher.setKey($0) == ScanMatcher.setKey(row[4]) } ?? false
        for key in ["\(look)", "\(look), \(row[5])"] {
            count(key, "cards")
            if reading.language == .ja { count(key, "japanese") }
            if score == 3 { count(key, "name exact") }
            if score >= 2 { count(key, "name good") }
            if number { count(key, "number") }
            if code { count(key, "set code") }
            if number, score >= 2 || code { count(key, "findable") }
        }
        if let catalog, let ranked = await lookUp(reading, catalog) {
            let right = ranked.first.map { ScanText.printedName($0.card.name) == row[6]
                && ScanText.numberKey($0.card.number) == ScanText.numberKey(row[3]) } ?? false
            let offered = ScanVersions.all(in: ranked, for: reading).prefix(24) + ranked.prefix(9)
            for key in ["\(look)", "\(look), \(row[5])"] {
                if right { count(key, "live: right card") }
                if offered.contains(where: { $0.card.imageBase == row[1] }) { count(key, "live: exact card offered") }
            }
        }
        if look == "photo", score < 2 || !number {
            let all = found.map(\.text)
            examples.append("\(row[2]) \(row[3]) \(row[4]) -> \(reading.name ?? "-") \(reading.number ?? "-") "
                + "\(reading.setCode ?? "-") | top: \(all.prefix(4).joined(separator: " / ")) | bottom: \(all.suffix(5).joined(separator: " / "))")
        }
    }
}
for key in tally.keys.sorted() { print(key, tally[key]!.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")) }
print("\nMisses (photo):")
examples.prefix(45).forEach { print($0) }

print("\nPicture distances from a photo: itself, same art in another foil, other art")
for row in rows where row[0] == "pair" {
    guard let itself = await download(row[1]), let same = await download(row[2]), let other = await download(row[3]) else { continue }
    let shot = photo(itself, "photo")
    let values = [itself, same, other].map { distance(shot, photo($0, "clean")) ?? -1 }
    print(values.map { String(format: "%.3f", $0) }.joined(separator: " "), row[4], "|", row[5])
}
