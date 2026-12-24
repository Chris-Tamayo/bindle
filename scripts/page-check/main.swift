// Runs the app's whole-page scan on page photos and counts the cards it gets
// right. Run it with scripts/page-check.sh. Set FLAGS="-D EVEN_GRID" to build
// it against the code from before PocketLattice.
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

extension CardRef { var variantLabel: String? { nil } }

/// Chris's first page scan, 2026-12-24.
let firstPage = [
    "https://assets.tcgdex.net/en/swsh/swshp/SWSH181", "https://assets.tcgdex.net/en/swsh/swsh9/156",
    "https://assets.tcgdex.net/en/sv/sv04/192", "https://tcgplayer-cdn.tcgplayer.com/product/579450",
    "https://assets.tcgdex.net/en/sv/sv03.5/200", "https://tcgplayer-cdn.tcgplayer.com/product/603760",
    "https://tcgplayer-cdn.tcgplayer.com/product/606039", "https://assets.tcgdex.net/en/sv/sv04.5/225",
    "https://tcgplayer-cdn.tcgplayer.com/product/478068",
]

enum Scene: String, CaseIterable {
    /// A page shown on a Mac: tabs above, the Dock below, grey around it.
    case screen
    /// Closer and off centre, between lines of text.
    case post
    /// A black binder page on a table, tilted, with glare.
    case binder
}

let context = CIContext()
let photoSize = CGSize(width: 3024, height: 4032)

func draw(_ size: CGSize, _ body: (CGContext) -> Void) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext) }
}

func fill(_ rect: CGRect, _ color: UIColor) {
    color.setFill()
    UIRectFill(rect)
}

func words(_ text: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat) {
    (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.black])
}

/// A photo of nine cards in one of the scenes.
func photo(of cards: [UIImage], _ scene: Scene) -> UIImage {
    let card: CGSize, step: CGSize, middle: CGPoint, tilt: CGFloat
    switch scene {
    case .screen: (card, step, middle, tilt) = (.init(width: 710, height: 990), .init(width: 760, height: 1030), .init(x: 1530, y: 2030), 0.008)
    case .post: (card, step, middle, tilt) = (.init(width: 680, height: 950), .init(width: 728, height: 985), .init(x: 1480, y: 2190), -0.01)
    case .binder: (card, step, middle, tilt) = (.init(width: 780, height: 1090), .init(width: 850, height: 1165), .init(x: 1500, y: 1980), 0.04)
    }
    let sharp = draw(photoSize) { canvas in
        fill(CGRect(origin: .zero, size: photoSize), scene == .binder ? UIColor(red: 0.55, green: 0.42, blue: 0.3, alpha: 1) : UIColor(white: 0.72, alpha: 1))
        if scene == .screen {
            fill(CGRect(x: 0, y: 0, width: 3024, height: 210), .black)
            fill(CGRect(x: 0, y: 210, width: 3024, height: 290), UIColor(red: 0.87, green: 0.82, blue: 0.9, alpha: 1))
            words("Profiles   Tab   Window   Help", 60, 90, 110)
            words("another_round_of_binder_page_designs_please_share", 64, 60, 390)
            fill(CGRect(x: 0, y: 3590, width: 3024, height: 442), UIColor(white: 0.06, alpha: 1))
            for icon in 0..<14 {
                UIColor(hue: CGFloat(icon) / 14, saturation: 0.7, brightness: 0.95, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: 60 + icon * 212, y: 3630, width: 160, height: 160), cornerRadius: 36).fill()
            }
        }
        if scene == .post {
            fill(CGRect(x: 0, y: 0, width: 3024, height: 690), UIColor(white: 0.9, alpha: 1))
            fill(CGRect(x: 0, y: 3680, width: 3024, height: 352), UIColor(white: 0.9, alpha: 1))
            words("Another round of binder page designs, please share any thoughts", 100, 40, 330)
            words("pages! As always, please share any cards and recommendations", 80, 40, 3800)
        }
        canvas.translateBy(x: middle.x, y: middle.y)
        canvas.rotate(by: tilt)
        let page = CGRect(x: -step.width * 1.5 - 10, y: -step.height * 1.5 - 10, width: step.width * 3 + 20, height: step.height * 3 + 20)
        fill(page, scene == .binder ? UIColor(white: 0.07, alpha: 1) : UIColor(white: 0.93, alpha: 1))
        canvas.interpolationQuality = .high
        for (index, picture) in cards.enumerated() {
            let x = CGFloat(index % 3 - 1) * step.width, y = CGFloat(index / 3 - 1) * step.height
            picture.draw(in: CGRect(x: x - card.width / 2, y: y - card.height / 2, width: card.width, height: card.height))
        }
    }
    guard var image = CIImage(image: sharp) else { return sharp }
    let extent = image.extent
    // A screen shows a card about 480 pixels wide however close the phone is.
    let blur = scene == .binder ? 1.4 : 2.2
    image = image.clampedToExtent().applyingGaussianBlur(sigma: blur).cropped(to: extent)
    let lens = CIFilter.perspectiveTransform()
    lens.inputImage = image
    lens.topLeft = CGPoint(x: 40, y: 4000)
    lens.topRight = CGPoint(x: 2990, y: 4032)
    lens.bottomLeft = CGPoint(x: 0, y: 0)
    lens.bottomRight = CGPoint(x: 3024, y: 20)
    image = lens.outputImage ?? image
    let light = CIFilter.colorControls()
    light.inputImage = image
    light.contrast = 1.2
    light.brightness = 0.04
    light.saturation = 1.1
    image = light.outputImage ?? image
    if scene != .binder {
        // The fine stripes a phone sees on a screen.
        let stripes = CIFilter.stripesGenerator()
        stripes.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 0.07)
        stripes.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0.07)
        stripes.width = 3
        if let pattern = stripes.outputImage?.transformed(by: .init(rotationAngle: 0.35)) { image = pattern.cropped(to: extent).composited(over: image) }
    } else {
        let glare = CIFilter.radialGradient()
        glare.center = CGPoint(x: 2100, y: 2600)
        glare.radius0 = 20
        glare.radius1 = 700
        glare.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 0.55)
        glare.color1 = CIColor(red: 1, green: 1, blue: 1, alpha: 0)
        if let spot = glare.outputImage { image = spot.cropped(to: extent).composited(over: image) }
    }
    return context.createCGImage(image, from: extent).map { UIImage(cgImage: $0) } ?? sharp
}

struct Tally: CustomStringConvertible {
    var cards = 0, found = 0, right = 0, picked = 0, marked = 0, wrong = 0, offered = 0
    var description: String {
        "\(cards) cards: \(right) right first, \(picked) picked by itself and right, \(marked) picked wrong but marked \"Which version?\", \(wrong) picked wrong, \(offered) offered, \(found) framed by edges"
    }
}

let catalog = SupabaseCardCatalog(baseURL: URL(string: "https://api.mybinder.tamago.studio")!, anonKey: "mybinder")
let lookup = await ScanLookup(catalog: catalog)

func confident(_ candidates: [ScanCandidate], _ reading: ScanReading) -> Bool {
    #if EVEN_GRID
    (candidates.first?.score ?? 0) >= ScanMatcher.confidentScore
    #else
    ScanMatcher.isConfident(candidates, for: reading)
    #endif
}

@MainActor
func check(_ sharp: UIImage, _ bases: [String], _ label: String, saving: Bool) async -> Tally {
    // Through a file, as a phone's photos are: compression changes which edges Vision finds.
    let page = sharp.jpegData(compressionQuality: 0.8).flatMap(UIImage.init(data:)) ?? sharp
    var tally = Tally()
    let started = Date()
    if saving { try? page.jpegData(compressionQuality: 0.85)?.write(to: URL(fileURLWithPath: "build/page-check/\(label).jpg")) }
    for pocket in await PageSplitter.split(page, layout: .pocket9) {
        if saving {
            try? pocket.image.jpegData(compressionQuality: 0.85)?.write(to: URL(fileURLWithPath: "build/page-check/\(label)-\(pocket.index + 1).jpg"))
        }
        #if EVEN_GRID
        let reading = ScanTextParser.parse(CardRecognizer.recognizeText(pocket.image))
        #else
        let reading = CardRecognizer.readCard(pocket.image)
        #endif
        if reading.number == nil {
            let texts = CardRecognizer.recognizeText(pocket.image).filter { $0.box.midY > 0.85 }.map(\.text)
            print("    no number in: \(texts.joined(separator: " / "))")
        }
        let candidates = (try? await lookup.candidates(for: reading, photo: pocket.image)) ?? []
        let truth = bases[pocket.index]
        let sure = confident(candidates, reading)
        let isRight = candidates.first?.card.imageBase == truth
        tally.cards += 1
        if pocket.foundCard { tally.found += 1 }
        if isRight { tally.right += 1 }
        let unsure = !ScanVersions.unsure(in: candidates, for: reading).isEmpty
        if sure { if isRight { tally.picked += 1 } else if unsure { tally.marked += 1 } else { tally.wrong += 1 } }
        if candidates.contains(where: { $0.card.imageBase == truth }) { tally.offered += 1 }
        let best = candidates.first.map { "\($0.card.name) \($0.card.number) (\($0.card.setName)) score \($0.score) picture \($0.imageDistance ?? -1)" } ?? "nothing"
        let own = candidates.first { $0.card.imageBase == truth }.map { "score \($0.score) picture \($0.imageDistance ?? -1)" } ?? "not offered"
        let next = candidates.dropFirst().first.map { "\($0.card.name) \($0.card.number) picture \($0.imageDistance ?? -1)" } ?? "-"
        print("  \(pocket.index + 1) \(isRight ? "right" : "WRONG")\(sure ? " picked" : " asks") edges:\(pocket.foundCard) "
            + "read \(reading.name ?? "-") \(reading.number ?? "-")/\(reading.total ?? "-") | \(best) | next \(next)\(isRight ? "" : " | true card \(truth) \(own)")")
    }
    print("\(label): \(tally) in \(String(format: "%.1f", -started.timeIntervalSinceNow)) s")
    return tally
}

func picture(_ base: String) async -> UIImage {
    guard let url = CardRef.imageURL(base: base, quality: "high") else { return UIImage() }
    return await CardImageLoader.shared.image(for: url) ?? UIImage()
}

/// Black Star promos: MyBinder's "Eevee evolutions" page, then each era's.
let promoPages = [
    ["svp/167", "svp/168", "svp/169", "sv08.5/033", "sv08.5/074", "sv08.5/059", "svp/170", "svp/171", "svp/172"].map { "https://assets.tcgdex.net/en/sv/" + $0 },
    ["sv/svp/043", "sv/svp/173", "sv/svp/174", "swsh/swshp/SWSH042", "swsh/swshp/SWSH118", "swsh/swshp/SWSH065",
     "sm/smp/SM174", "bw/bwp/BW94", "bw/bwp/BW88"].map { "https://assets.tcgdex.net/en/" + $0 },
    ["https://tcgplayer-cdn.tcgplayer.com/product/713267", "https://tcgplayer-cdn.tcgplayer.com/product/680449",
     "https://tcgplayer-cdn.tcgplayer.com/product/637077", "https://tcgplayer-cdn.tcgplayer.com/product/518861"]
        + ["swsh/swshp/SWSH191", "xy/xyp/XY04", "xy/xyp/XY121", "hgss/hgssp/HGSS11", "base/basep/11"].map { "https://assets.tcgdex.net/en/" + $0 },
]

let arguments = CommandLine.arguments.dropFirst()
if let path = arguments.first(where: { !$0.hasPrefix("--") }) {
    guard let image = UIImage(contentsOfFile: path) else { fatalError("can't open \(path)") }
    _ = await check(image, arguments.contains("--eevee") ? promoPages[0] : firstPage, "photo", saving: true)
    exit(0)
}
if arguments.contains("--promos") {
    for (index, bases) in promoPages.enumerated() {
        var cards: [UIImage] = []
        for base in bases { cards.append(await picture(base)) }
        for scene in Scene.allCases { _ = await check(photo(of: cards, scene), bases, "promos-\(index + 1)-\(scene.rawValue)", saving: false) }
    }
    exit(0)
}
var first: [UIImage] = []
for base in firstPage { first.append(await picture(base)) }
if !arguments.contains("--odd"), !arguments.contains("--even") {
    for scene in Scene.allCases { _ = await check(photo(of: first, scene), firstPage, "first-\(scene.rawValue)", saving: true) }
}
if arguments.contains("--first") { exit(0) }

let rows = try String(contentsOfFile: "scripts/scan-check/cards.csv", encoding: .utf8).split(separator: "\n")
    .map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }.filter { $0[0] == "read" }
// Every tenth card, so each page mixes eras and languages.
let mixed = (0..<10).flatMap { start in stride(from: start, to: rows.count, by: 10).map { rows[$0][1] } }
var totals: [Scene: Tally] = [:]
// "--odd" and "--even" check half the mixed pages each, to run side by side.
let half = arguments.contains("--odd") ? 0 : arguments.contains("--even") ? 1 : nil
for page in 0..<min(18, mixed.count / 9) where half == nil || page % 2 == half {
    let bases = Array(mixed[(page * 9)..<(page * 9 + 9)])
    var cards: [UIImage] = []
    for base in bases { cards.append(await picture(base)) }
    let scene = Scene.allCases[page % 3]
    let tally = await check(photo(of: cards, scene), bases, "page-\(page + 1)-\(scene.rawValue)", saving: false)
    var total = totals[scene] ?? Tally()
    total.cards += tally.cards; total.found += tally.found; total.right += tally.right
    total.picked += tally.picked; total.wrong += tally.wrong; total.marked += tally.marked; total.offered += tally.offered
    totals[scene] = total
}
print("\nMixed pages")
for scene in Scene.allCases { print(scene.rawValue, totals[scene] ?? Tally()) }
