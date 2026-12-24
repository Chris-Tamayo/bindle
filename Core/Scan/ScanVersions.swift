import Foundation

/// Tells "which card" from "which version of it": the same card reprinted in
/// another set, with a promo stamp or in another foil. Pure, so tests can
/// check it.
enum ScanVersions {
    /// Most versions offered; a common Pokémon with no number read can have hundreds.
    static let limit = 24
    /// Pictures this close to the best one can't be told apart, as with the
    /// same art in two sets.
    static let pictureMargin: Float = 0.15

    /// The best match and the other versions of it, likeliest first. Just the
    /// best match when there are none.
    static func all(in ranked: [ScanCandidate], for reading: ScanReading) -> [ScanCandidate] {
        guard let best = ranked.first else { return [] }
        let same = ranked.filter { isSameCard($0.card, best.card, reading) }
        return Array(same.prefix(limit))
    }

    /// The versions the scan can't choose between, likeliest first; empty when
    /// one is a clear match or the card itself isn't certain.
    static func unsure(in ranked: [ScanCandidate], for reading: ScanReading) -> [ScanCandidate] {
        guard let best = ranked.first, knowsCard(best, reading) else { return [] }
        let tied = all(in: ranked, for: reading).filter { $0.score >= best.score && !looksDifferent($0, best) }
        return tied.count > 1 ? tied : []
    }

    /// Puts the plain card ahead of its stamped and patterned versions when
    /// the picture can't tell them apart: it is the common one.
    static func plainFirst(_ ranked: [ScanCandidate]) -> [ScanCandidate] {
        guard let best = ranked.first, ScanText.printedName(best.card.name) != best.card.name,
              let plain = ranked.firstIndex(where: {
                  $0.score == best.score && !looksDifferent($0, best)
                      && $0.card.name == ScanText.printedName(best.card.name) && $0.card.setName == best.card.setName
              }) else { return ranked }
        var result = ranked
        result.insert(result.remove(at: plain), at: 0)
        return result
    }

    private static func knowsCard(_ best: ScanCandidate, _ reading: ScanReading) -> Bool {
        ScanMatcher.nameScore(best.card, reading.name) >= 2 || best.score >= ScanMatcher.confidentScore
    }

    /// The same name, and the same number when one was read.
    private static func isSameCard(_ card: CardRef, _ best: CardRef, _ reading: ScanReading) -> Bool {
        guard card.language == best.language, ScanText.printedName(card.name) == ScanText.printedName(best.name) else { return false }
        return reading.number == nil || ScanText.numberKey(card.number) == ScanText.numberKey(best.number)
    }

    private static func looksDifferent(_ candidate: ScanCandidate, _ best: ScanCandidate) -> Bool {
        guard let distance = candidate.imageDistance, let closest = best.imageDistance else { return false }
        return distance - closest > pictureMargin
    }
}
