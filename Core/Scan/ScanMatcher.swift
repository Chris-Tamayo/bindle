import Foundation

/// A catalog card the scan might be, with how well it fits.
struct ScanCandidate: Identifiable, Equatable, Sendable {
    let card: CardRef
    /// Text fit: name, number and set size. Higher is better.
    let score: Double
    /// How different the photo looks from the card's catalog picture
    /// (Vision feature print distance). Lower is closer; nil when not compared.
    var imageDistance: Float?

    var id: String { card.id }
}

/// Turns a `ScanReading` into catalog searches and ranks what comes back.
/// Pure, so the ranking is tested with fixture readings.
enum ScanMatcher {
    /// Name and number together, a full match.
    static let confidentScore = 5.0

    /// Catalog searches to run, most specific first. The catalog matches each
    /// word as the start of a word of the card's name, set or number.
    static func requests(for reading: ScanReading) -> [CardSearchRequest] {
        var queries: [String] = []
        let name = reading.name.map(searchableName)
        let numbers = reading.number.map { number in
            // As printed ("058", "TG05") and without zero padding ("58", "TG5"), since sets store either.
            Array(NSOrderedSet(array: [number.lowercased(), ScanText.numberKey(number).lowercased()])) as? [String] ?? []
        } ?? []
        // Japanese cards are catalogued under English names, so a Japanese
        // name can't be searched: the number (and the picture) find them.
        let nameSearchable = name.map { !$0.isEmpty && !ScanText.hasJapanese($0) } ?? false
        if nameSearchable, let name {
            for number in numbers { queries.append("\(name) \(number)") }
            queries.append(name)
        }
        if reading.language == .ja || !nameSearchable {
            queries += numbers
        }
        var seen = Set<String>()
        return queries.filter { seen.insert($0).inserted }.map { query in
            CardSearchRequest(query: query, language: reading.language, limit: 100)
        }
    }

    /// Candidates best first: text fit, then (for ties) the closest picture.
    /// `setTotals` maps a set name to its card count, so a printed "/102"
    /// favours the set that size.
    static func rank(_ cards: [CardRef], for reading: ScanReading,
                     setTotals: [String: Int] = [:], imageDistances: [String: Float] = [:]) -> [ScanCandidate] {
        var seen = Set<String>()
        let unique = cards.filter { seen.insert($0.id).inserted }
        let scored = unique.enumerated().map { offset, card in
            (offset, ScanCandidate(card: card, score: score(card, for: reading, setTotals: setTotals),
                                   imageDistance: imageDistances[card.id]))
        }
        return scored.sorted { lhs, rhs in
            if lhs.1.score != rhs.1.score { return lhs.1.score > rhs.1.score }
            switch (lhs.1.imageDistance, rhs.1.imageDistance) {
            case let (left?, right?) where left != right: return left < right
            case (.some, nil): return true
            case (nil, .some): return false
            default: return lhs.0 < rhs.0
            }
        }.map(\.1)
    }

    /// Name 0-3, number -1-3, set size 0-1.
    static func score(_ card: CardRef, for reading: ScanReading, setTotals: [String: Int] = [:]) -> Double {
        nameScore(card.name, reading.name) + numberScore(card.number, reading)
            + totalScore(setTotals[card.setName], reading.total)
    }

    /// 3 exact, 2 one starts the other ("Pikachu" / "Pikachu ex"), else
    /// trigram similarity in half steps so near-equal reads tie and the
    /// picture decides.
    static func nameScore(_ cardName: String, _ read: String?) -> Double {
        guard let read else { return 0 }
        let card = SearchNormalizer.normalize(cardName)
        let scanned = SearchNormalizer.normalize(read)
        guard !card.isEmpty, !scanned.isEmpty else { return 0 }
        if card == scanned || card.replacingOccurrences(of: " ", with: "") == scanned.replacingOccurrences(of: " ", with: "") {
            return 3
        }
        if card.hasPrefix(scanned + " ") || scanned.hasPrefix(card + " ") { return 2 }
        let cardGrams = SearchNormalizer.trigrams(card)
        let scanGrams = SearchNormalizer.trigrams(scanned)
        guard !cardGrams.isEmpty, !scanGrams.isEmpty else { return 0 }
        let similarity = Double(cardGrams.intersection(scanGrams).count) / Double(cardGrams.union(scanGrams).count)
        return (similarity * 4).rounded(.down) / 2 // 0, 0.5, 1, 1.5 (2 at identical, handled above)
    }

    /// 3 same number, 1.5 same digits ("SWSH001" read as "001"), -1 a
    /// different number (a misread name shouldn't win on its own), 0 unknown.
    static func numberScore(_ cardNumber: String, _ reading: ScanReading) -> Double {
        guard let read = reading.number, !cardNumber.isEmpty else { return 0 }
        if ScanText.numberKey(cardNumber) == ScanText.numberKey(read) { return 3 }
        if let card = ScanText.numberValue(cardNumber), card == ScanText.numberValue(read) { return 1.5 }
        return -1
    }

    static func totalScore(_ setTotal: Int?, _ printed: String?) -> Double {
        guard let setTotal, let printed, let value = Int(printed) else { return 0 }
        return setTotal == value ? 1 : 0
    }

    /// The name as a search: letters, digits and spaces only.
    static func searchableName(_ name: String) -> String {
        SearchNormalizer.normalize(name)
    }
}
