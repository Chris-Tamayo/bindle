import UIKit

/// Catalog lookup and ranking for one reading, shared by single-card and
/// whole-page scans: the reading's searches, set totals, and a picture
/// comparison to split printings whose text is the same.
@MainActor
final class ScanLookup {
    /// Pictures compared per card: enough to split same-name, same-number
    /// printings across sets without a long wait.
    static let comparedPictures = 8

    private let catalog: any CardCatalog
    private let loadImage: @Sendable (URL) async -> UIImage?
    private var setTotals: [CardLanguage: [String: Int]] = [:]

    init(catalog: any CardCatalog,
         loadImage: @escaping @Sendable (URL) async -> UIImage? = { await CardImageLoader.shared.image(for: $0) }) {
        self.catalog = catalog
        self.loadImage = loadImage
    }

    /// Ranked candidates, best first. Empty when nothing was found, or the
    /// best has no real match while a name was read.
    func candidates(for reading: ScanReading, photo: UIImage) async throws -> [ScanCandidate] {
        guard !reading.isEmpty else { return [] }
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
        guard let best = ranked.first, best.score > 0 || reading.name == nil else { return [] }
        return ranked
    }

    private func totals(for language: CardLanguage) async -> [String: Int] {
        if let cached = setTotals[language] { return cached }
        let sets = (try? await catalog.sets(language: language)) ?? []
        let totals = Dictionary(sets.compactMap { set in set.totalCards.map { (set.name, $0) } }) { first, _ in first }
        setTotals[language] = totals
        return totals
    }
}
