import Foundation

/// A catalog card the scan might be, with how well it fits.
struct ScanCandidate: Identifiable, Equatable, Sendable {
    let card: CardRef
    /// Text fit: name, number and set size. Higher is better.
    let score: Double
    /// How different the photo looks from the card's catalog picture
    /// (Vision feature print distance). Lower is closer; nil when not compared.
    var imageDistance: Float?
    /// The year its set came out, to tell reprints apart.
    var year: String?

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
        let named = name.flatMap { $0.isEmpty ? nil : $0 }
        if let named {
            // The start of a name finds it, so an "ex" that was misread doesn't matter.
            let start = ScanText.hasJapanese(named) ? stem(named) : named
            for number in numbers { queries.append("\(start) \(number)") }
        }
        // The set code printed on Japanese cards finds one whose name was
        // misread or isn't in the catalog: "sv2a 006".
        if let code = reading.printedSet.map(setKey) {
            for number in numbers { queries.append("\(code) \(number)") }
        }
        if let named {
            queries.append(named)
            // "blastoise v" also finds the ex and the plain card, in case the ending was misread.
            queries.append(ScanText.hasJapanese(named) ? stem(named) : withoutEnding(named))
        }
        if reading.language == .ja || named == nil {
            queries += numbers
        }
        var seen = Set<String>()
        return queries.filter { seen.insert($0).inserted }.map { query in
            CardSearchRequest(query: query, language: reading.language, limit: 100)
        }
    }

    /// True once a search found the card itself, so the broader ones can be
    /// skipped: its number, with its name or its set code.
    static func isSettled(_ found: [CardRef], for reading: ScanReading) -> Bool {
        found.contains { card in
            numberScore(card.number, reading) == 3
                && (nameScore(card, reading.name) >= 2 || setCodeScore(card.setName, reading.printedSet) > 0)
        }
    }

    /// Sure enough to pick without asking: name and number fit, or the name
    /// fits and the picture is clearly this card's (page photos are often too
    /// small for the number). Reprints with the same art stay together.
    static func isConfident(_ ranked: [ScanCandidate], for reading: ScanReading) -> Bool {
        guard let best = ranked.first else { return false }
        // A number read wrong can fit another card: the picture mustn't disagree.
        if best.score >= confidentScore {
            guard let distance = best.imageDistance else { return true }
            let closer = ranked.contains { other in
                nameScore(other.card, reading.name) >= 2 && distance - (other.imageDistance ?? .infinity) >= ScanVersions.pictureMargin
            }
            return distance <= otherPicture && !closer
        }
        guard nameScore(best.card, reading.name) >= 2, let closest = best.imageDistance, closest <= samePicture else { return false }
        let alike = ranked.filter { $0.id != best.id && ($0.imageDistance ?? .infinity) - closest <= ScanVersions.pictureMargin }
        return alike.count <= 3
    }

    /// A photo of a card is about this close to its own catalog picture.
    static let samePicture: Float = 0.6
    /// From here on the picture is probably another card's.
    static let otherPicture: Float = 0.8
    /// How much text fit a closer picture makes up for: enough for a missed
    /// "ex" or set size, never for a wrong number.
    static let pictureWeight = 6.0

    /// Candidates best first: text fit and the closest picture together.
    /// `setTotals` maps a set name to its card count, so a printed "/102"
    /// favours the set that size.
    static func rank(_ cards: [CardRef], for reading: ScanReading,
                     setTotals: [String: Set<Int>] = [:], imageDistances: [String: Float] = [:]) -> [ScanCandidate] {
        var seen = Set<String>()
        let unique = cards.filter { seen.insert($0.id).inserted }
        let scored = unique.enumerated().map { offset, card in
            (offset, ScanCandidate(card: card, score: score(card, for: reading, setTotals: setTotals),
                                   imageDistance: imageDistances[card.id]))
        }
        // One without a picture to compare counts as the least alike.
        let farthest = (imageDistances.values.max() ?? 0) + 0.05
        func fit(_ candidate: ScanCandidate) -> Double {
            imageDistances.isEmpty ? candidate.score : candidate.score - pictureWeight * Double(candidate.imageDistance ?? farthest)
        }
        return scored.sorted { lhs, rhs in
            let left = fit(lhs.1), right = fit(rhs.1)
            if abs(left - right) > 0.0001 { return left > right }
            switch (lhs.1.imageDistance, rhs.1.imageDistance) {
            case let (left?, right?) where left != right: return left < right
            case (.some, nil): return true
            case (nil, .some): return false
            default: return lhs.0 < rhs.0
            }
        }.map(\.1)
    }

    /// Name -1-3, number -1-3, set size 0-1, set code 0-2. An oversize card
    /// comes just after its normal twin, so it never makes the choice unclear.
    static func score(_ card: CardRef, for reading: ScanReading, setTotals: [String: Set<Int>] = [:]) -> Double {
        let oversize: Double = card.setName == "Jumbo cards" ? 0.5 : 0
        return nameScore(card, reading.name) + numberScore(card.number, reading)
            + totalScore(setTotals[card.setName], reading.total) + setCodeScore(card.setName, reading.printedSet) - oversize
    }

    /// The printed name against the card's: the Japanese one for a Japanese
    /// reading. Notes like "(Mirror Holofoil)" aren't printed on the card.
    static func nameScore(_ card: CardRef, _ read: String?) -> Double {
        guard let read, ScanText.hasJapanese(read) else { return nameScore(ScanText.printedName(card.name), read) }
        guard let name = card.nameJa ?? (ScanText.hasJapanese(card.name) ? card.name : nil) else { return 0 }
        return japaneseNameScore(name, read)
    }

    /// 3 exact, 2 the same but for an ending like "ex" or "VMAX" (often
    /// misread, as it's a logo), else similarity up to 1.5, or -1 for another name.
    static func japaneseNameScore(_ cardName: String, _ read: String) -> Double {
        let card = compact(cardName)
        let scanned = compact(read)
        guard !card.isEmpty, !scanned.isEmpty else { return 0 }
        if card == scanned { return 3 }
        if stem(card) == stem(scanned) { return 2 }
        let cardPairs = pairs(card)
        let readPairs = pairs(scanned)
        let similarity = Double(cardPairs.intersection(readPairs).count) / Double(max(1, cardPairs.union(readPairs).count))
        return similarity == 0 ? -1 : min(1.5, (similarity * 4).rounded(.down) / 2)
    }

    /// Without spaces, and small kana as large ones, which look alike in print.
    private static func compact(_ text: String) -> String {
        let small = Array("ァィゥェォッャュョぁぃぅぇぉっゃゅょ"), large = Array("アイウエオツヤユヨあいうえおつやゆよ")
        return String(SearchNormalizer.normalize(text).filter { $0 != " " }.map { character in
            small.firstIndex(of: character).map { large[$0] } ?? character
        })
    }

    /// "blastoise ex" -> "blastoise".
    static func withoutEnding(_ name: String) -> String {
        ScanText.replacing(#" (ex|v|gx|vmax|vstar)$"#, in: name) { _ in "" }
    }

    /// "リザードンex" -> "リザードン".
    static func stem(_ name: String) -> String {
        guard let last = name.lastIndex(where: { !$0.isASCII }) else { return name }
        return String(name[...last])
    }

    private static func pairs(_ text: String) -> Set<String> {
        Set(zip(text, text.dropFirst()).map { "\($0)\($1)" })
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

    static func totalScore(_ setTotals: Set<Int>?, _ printed: String?) -> Double {
        guard let setTotals, let printed, let value = Int(printed) else { return 0 }
        return setTotals.contains(value) ? 1 : 0
    }

    /// Japanese sets are named after their code: "SV2a: Pokemon Card 151",
    /// "SV-P Promotional Cards".
    static func setCodeScore(_ setName: String, _ code: String?) -> Double {
        guard let code, let prefix = setName.split(whereSeparator: { $0 == ":" || $0 == " " }).first else { return 0 }
        return setKey(String(prefix)) == setKey(code) ? 2 : 0
    }

    /// "SV2a" and "SM8+" as the catalog's search writes them: "sv2a", "sm8".
    static func setKey(_ code: String) -> String {
        code.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// The name as a search: letters, digits and spaces only. Japanese loses
    /// its spaces too, since recognition adds and drops them.
    static func searchableName(_ name: String) -> String {
        guard ScanText.hasJapanese(name) else { return SearchNormalizer.normalize(name) }
        // Keeps voicing marks (ガ isn't カ), which the catalog's search needs.
        return String(name.precomposedStringWithCompatibilityMapping.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "ー" })
    }
}
