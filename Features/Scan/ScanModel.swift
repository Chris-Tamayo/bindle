import Observation
import UIKit

/// The best match and the other cards it might be.
struct ScanResult: Equatable {
    let photo: UIImage
    let reading: ScanReading
    let candidates: [ScanCandidate]
    /// The user picked the version, so it isn't asked again.
    var versionChosen = false

    var best: ScanCandidate? { candidates.first }
    var alternatives: [ScanCandidate] { Array(candidates.dropFirst().prefix(8)) }
    /// This card in other sets, stamps and foils, itself included.
    var versions: [ScanCandidate] { ScanVersions.all(in: candidates, for: reading) }
    /// The versions to ask about: the card is known, its version isn't.
    var unsureVersions: [ScanCandidate] { versionChosen ? [] : ScanVersions.unsure(in: candidates, for: reading) }
    /// Name and number both matched, or the picture did: worth saying "Match".
    var isConfident: Bool { ScanMatcher.isConfident(candidates, for: reading) }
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

    private let lookup: ScanLookup
    private let analytics: Analytics?

    init(catalog: any CardCatalog, analytics: Analytics? = nil,
         loadImage: @escaping @Sendable (URL) async -> UIImage? = { await CardImageLoader.shared.image(for: $0) }) {
        self.lookup = ScanLookup(catalog: catalog, loadImage: loadImage)
        self.analytics = analytics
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
            let ranked = try await lookup.candidates(for: reading, photo: photo)
            guard !ranked.isEmpty else {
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

    /// Puts a picked alternative or version first.
    func choose(_ candidate: ScanCandidate) {
        guard case .review(let result) = phase else { return }
        let rest = result.candidates.filter { $0.id != candidate.id }
        phase = .review(ScanResult(photo: result.photo, reading: result.reading, candidates: [candidate] + rest, versionChosen: true))
    }

    func added(to destination: String) {
        addedCount += 1
        analytics?.track(.scanAdded, ["to": destination])
    }

    /// Back to the camera for the next card.
    func next() {
        phase = .camera
    }
}
