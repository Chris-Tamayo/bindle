import UIKit

/// Catalog lookup and ranking for one reading, shared by single-card and
/// whole-page scans: the reading's searches, set sizes, and a picture
/// comparison to split printings whose text is the same.
@MainActor
final class ScanLookup {
    /// Pictures compared per card: enough to split same-name, same-number
    /// printings across sets without a long wait.
    static let comparedPictures = 8
    /// The most compared when that many cards fit the text equally well.
    static let mostComparedPictures = 24
    /// Without a number that fits, every card with the name could be it, and
    /// only the picture can tell.
    static let mostWithoutNumber = 100

    private let catalog: any CardCatalog
    private let loadImage: @Sendable (URL) async -> UIImage?
    private var sets: [CardLanguage: [String: CardSetSummary]] = [:]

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
            if ScanMatcher.isSettled(found, for: reading) { break }
        }
        let sets = await setsByName(for: reading.language)
        let totals = sets.mapValues { Set([$0.totalCards, $0.officialCards].compactMap { $0 }) }
        var ranked = ScanMatcher.rank(found, for: reading, setTotals: totals)
        // Ties on text (same name and number in several sets or printings, or
        // no number): compare the photo with each one's catalog picture.
        let settled = ScanMatcher.isSettled(found, for: reading)
        let top = ranked.first?.score ?? 0
        let tied = ranked.prefix { settled ? $0.score == top : $0.score >= top - 1 }.count
        let most = settled ? Self.mostComparedPictures : Self.mostWithoutNumber
        let close = ranked.prefix(min(max(tied, Self.comparedPictures), most)).map(\.card)
        if close.count > 1 {
            let distances = await CardRecognizer.imageDistances(from: photo, to: close, load: loadImage)
            ranked = ScanMatcher.rank(found, for: reading, setTotals: totals, imageDistances: distances)
        }
        guard let best = ranked.first, best.score > 0 || reading.name == nil else { return [] }
        return ScanVersions.plainFirst(ranked).map { candidate in
            var candidate = candidate
            candidate.year = sets[candidate.card.setName]?.releaseDate.map { String($0.prefix(4)) }
            return candidate
        }
    }

    private func setsByName(for language: CardLanguage) async -> [String: CardSetSummary] {
        if let cached = sets[language] { return cached }
        guard let list = try? await catalog.sets(language: language) else { return [:] }
        let byName = Dictionary(list.map { ($0.name, $0) }) { first, _ in first }
        sets[language] = byName
        return byName
    }
}
