import Observation
import UIKit

/// The best match and the other cards it might be.
struct ScanResult: Equatable {
    let photo: UIImage
    let reading: ScanReading
    let candidates: [ScanCandidate]

    var best: ScanCandidate? { candidates.first }
    var alternatives: [ScanCandidate] { Array(candidates.dropFirst().prefix(8)) }
    /// Name and number both matched: worth saying "Looks like".
    var isConfident: Bool { (best?.score ?? 0) >= ScanMatcher.confidentScore }
}

/// One scanning session: photo in, ranked catalog matches out, and a count
/// of the cards added so far for scanning a stack. Free and unlimited.
@MainActor
@Observable
final class ScanModel {
    enum Phase: Equatable {
        case camera
        case reading
        case review(ScanResult)
        /// Nothing readable or no catalog match: say so, offer search.
        case noMatch(ScanReading, UIImage)
        case failed(CardCatalogError)
    }

    private(set) var phase: Phase = .camera
    /// Cards added in this session, for "3 added" while scanning a stack.
    private(set) var addedCount = 0
    /// The card from the last photo, for the reading screen and retries.
    private(set) var lastPhoto: UIImage?
    private(set) var lastReading: ScanReading?

    /// What to prefill when the user searches instead: the name read, else the number.
    var searchHint: String {
        guard let reading = lastReading else { return "" }
        if let name = reading.name, !ScanText.hasJapanese(name) { return name }
        return reading.number ?? ""
    }

    private let catalog: any CardCatalog
    private let analytics: Analytics?
    private let loadImage: @Sendable (URL) async -> UIImage?
    private var setTotals: [CardLanguage: [String: Int]] = [:]

    /// Pictures compared per scan: enough to split same-name, same-number
    /// printings across sets without a long wait.
    static let comparedPictures = 8

    init(catalog: any CardCatalog, analytics: Analytics? = nil,
         loadImage: @escaping @Sendable (URL) async -> UIImage? = { await CardImageLoader.shared.image(for: $0) }) {
        self.catalog = catalog
        self.analytics = analytics
        self.loadImage = loadImage
    }

    func scan(_ photo: UIImage) async {
        lastPhoto = photo
        phase = .reading
        analytics?.track(.scanStarted)
        let read = await CardRecognizer.read(photo)
        lastPhoto = read.card
        await match(read.reading, photo: read.card)
    }

    /// Catalog lookup and ranking for a reading. Separate from `scan` so
    /// tests can feed readings without Vision.
    func match(_ reading: ScanReading, photo: UIImage) async {
        lastPhoto = photo
        lastReading = reading
        guard !reading.isEmpty else {
            phase = .noMatch(reading, photo)
            return
        }
        do {
            var found: [CardRef] = []
            for request in ScanMatcher.requests(for: reading) {
                found += try await catalog.search(request)
                // A name + number search that finds anything is specific enough.
                if !found.isEmpty, request.query.contains(" ") { break }
            }
            let totals = await totals(for: reading.language)
            var ranked = ScanMatcher.rank(found, for: reading, setTotals: totals)
            // Ties on text (same name and number in several sets or printings):
            // compare the photo with each one's catalog picture.
            let close = ranked.prefix(Self.comparedPictures).map(\.card)
            if close.count > 1 {
                let distances = await CardRecognizer.imageDistances(from: photo, to: close, load: loadImage)
                ranked = ScanMatcher.rank(found, for: reading, setTotals: totals, imageDistances: distances)
            }
            guard let best = ranked.first, best.score > 0 || reading.name == nil else {
                phase = .noMatch(reading, photo)
                return
            }
            let result = ScanResult(photo: photo, reading: reading, candidates: ranked)
            analytics?.track(.scanMatched, ["confident": result.isConfident ? "true" : "false",
                                            "language": reading.language.rawValue])
            phase = .review(result)
        } catch {
            phase = .failed(error as? CardCatalogError ?? .offline)
        }
    }

    /// After a lookup failed (offline): try the same reading again.
    func retry() async {
        guard let reading = lastReading, let photo = lastPhoto else { return next() }
        phase = .reading
        await match(reading, photo: photo)
    }

    /// A card found by searching instead: reviewed like a match.
    func picked(_ card: CardRef) {
        let reading = lastReading ?? ScanReading()
        let candidate = ScanCandidate(card: card, score: ScanMatcher.score(card, for: reading))
        phase = .review(ScanResult(photo: lastPhoto ?? UIImage(), reading: reading, candidates: [candidate]))
    }

    /// Puts a picked alternative first.
    func choose(_ candidate: ScanCandidate) {
        guard case .review(let result) = phase else { return }
        let rest = result.candidates.filter { $0.id != candidate.id }
        phase = .review(ScanResult(photo: result.photo, reading: result.reading, candidates: [candidate] + rest))
    }

    func added(to destination: String) {
        addedCount += 1
        analytics?.track(.scanAdded, ["to": destination])
    }

    /// Back to the camera for the next card.
    func next() {
        phase = .camera
    }

    private func totals(for language: CardLanguage) async -> [String: Int] {
        if let cached = setTotals[language] { return cached }
        let sets = (try? await catalog.sets(language: language)) ?? []
        let totals = Dictionary(sets.compactMap { set in set.totalCards.map { (set.name, $0) } }) { first, _ in first }
        setTotals[language] = totals
        return totals
    }
}
