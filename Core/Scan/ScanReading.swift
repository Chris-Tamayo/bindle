import CoreGraphics
import Foundation

/// One line of text Vision read off a card photo. `box` is in the card's
/// unit square with the origin at the top left (Vision's is bottom left).
struct OCRLine: Equatable, Sendable {
    var text: String
    var box: CGRect

    init(_ text: String, box: CGRect) {
        self.text = text
        self.box = box
    }
}

/// What the scanner could read off a card: its name and collector number.
/// Either may be missing (glare, a sleeve, an unusual layout).
struct ScanReading: Equatable, Sendable {
    /// "Pikachu", "Charizard ex", "リザードンex".
    var name: String?
    /// The number as printed, without the total: "058", "TG05", "SWSH001", "045".
    var number: String?
    /// What follows the slash: "102", "TG30", or a Japanese promo code like "SV-P".
    var total: String?
    /// The set code Japanese cards print by the number: "SV2a", "S12a".
    var setCode: String?
    var language: CardLanguage = .en

    /// The set as the card prints it: its code, or the promo code by the number.
    var printedSet: String? { setCode ?? total.flatMap { $0.hasSuffix("P") ? $0 : nil } }

    var isEmpty: Bool { name == nil && number == nil }

    /// "TG5", "SWSH1", "58": comparable whatever the zero padding.
    var numberKey: String? { number.map(ScanText.numberKey) }
}

/// Reads a `ScanReading` out of the text lines on a card. Pure, so the rules
/// are tested on OCR strings without a camera.
enum ScanTextParser {
    static func parse(_ lines: [OCRLine], names: CardNames = .shared) -> ScanReading {
        let promo = number(in: lines, japanese: true)
        let japanese = looksJapanese(lines) || promo?.total?.hasSuffix("-P") ?? false
        let found = japanese ? promo : number(in: lines)
        let candidates = japanese ? japaneseNames(in: lines) : self.names(in: lines)
        return ScanReading(name: bestName(candidates, names), number: found?.number, total: found?.total,
                           setCode: japanese ? setCode(in: lines) : nil, language: japanese ? .ja : .en)
    }

    /// The biggest line that is a card's name or nearly one, corrected; else
    /// the biggest line as it was read.
    private static func bestName(_ lines: [NameLine], _ names: CardNames) -> String? {
        guard let biggest = lines.first else { return nil }
        let big = lines.filter { $0.box.height > biggest.box.height * 0.6 }
        return big.lazy.compactMap { names.closest(to: $0.name) }.first
            ?? big.lazy.compactMap { names.inside($0.name) }.first ?? biggest.name
    }

    /// A line that could be the card's name.
    struct NameLine {
        let name: String
        let box: CGRect

        /// Taller text first; ties go to the higher line.
        static func before(_ lhs: NameLine, _ rhs: NameLine) -> Bool {
            abs(lhs.box.height - rhs.box.height) > 0.004 ? lhs.box.height > rhs.box.height : lhs.box.minY < rhs.box.minY
        }
    }

    /// Enough of the text is Japanese. English cards read in Japanese come
    /// back with a stray character or two among all their Latin letters.
    static func looksJapanese(_ lines: [OCRLine]) -> Bool {
        let text = lines.map(\.text).joined()
        let japanese = text.filter { ScanText.hasJapanese(String($0)) }.count
        let latin = text.filter { $0.isASCII && $0.isLetter }.count
        return japanese > 2 && japanese * 5 >= latin
    }

    /// The lines of a second, English reading worth adding to a Japanese
    /// one: those with a collector number or a set code.
    static func bottomLines(_ lines: [OCRLine]) -> [OCRLine] {
        lines.filter { number(in: $0.text, japanese: true) != nil || setCode(in: [$0]) != nil }
    }

    // MARK: Set code

    /// "SV2a", "S12a", "SM8b" or "M1L", printed small at the bottom of
    /// Japanese cards since Sun & Moon.
    static func setCode(in lines: [OCRLine]) -> String? {
        // A stylised letter in front often runs into SV and SM: "GSV4a".
        let pattern = #"((?:(?<![0-9])(?:SV|SM|sv|sm)|(?<![A-Za-z0-9])[SMsm])[0-9]{1,2}[A-Za-z+]?)(?![A-Za-z0-9])"#
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) where line.box.midY > 0.75 {
            let text = line.text.replacingOccurrences(of: "$", with: "S")
            guard let found = ScanText.groups(pattern, in: text)?.first else { continue }
            // No set code ends in "o": it's a misread "a".
            return found.lowercased().hasSuffix("o") ? "\(found.dropLast())a" : found
        }
        return nil
    }

    // MARK: Collector number

    /// The collector number, looked for at the bottom of the card first,
    /// where every modern card prints it.
    static func number(in lines: [OCRLine], japanese: Bool = false) -> (number: String, total: String?)? {
        let bottomFirst = lines.sorted { $0.box.midY > $1.box.midY }
        for line in bottomFirst {
            if let found = number(in: line.text, japanese: japanese) { return found }
        }
        return japanese ? nil : promoNumber(in: bottomFirst)
    }

    /// "167" alone in the bottom left corner: a promo from Scarlet & Violet on
    /// ("SVP EN 167 ★"), whose tiny code was read apart from it or not at all.
    private static func promoNumber(in lines: [OCRLine]) -> (number: String, total: String?)? {
        let corner = lines.filter { $0.box.midY > 0.88 && $0.box.minX < 0.4 }.map { ScanText.cleanNumberText($0.text) }
        let numbers = corner.compactMap { text in
            ScanText.groups(#"^[^0-9/©]*(?<![0-9A-Z])([0-9]{3})(?![0-9A-Z])[^0-9/]*$"#, in: text)?.first
        }
        guard let number = numbers.first else { return nil }
        let code = corner.lazy.compactMap { ScanText.groups(promoCode, in: $0)?.first }.first
        return (number, code.map(promoSet))
    }

    /// SVP or MEP, with a regulation mark that ran into it and the usual misreads.
    private static let promoCode = "(?<![A-Z])[A-Z]?([S5$][VY][PF]|ME[PF])"

    /// A promo's number. Its slanted 1 is often read as a T: "T00".
    private static let promoDigits = "(?=T{0,2}[0-9])([0-9T]{1,3})(?![0-9T])"

    private static func promoSet(_ code: String) -> String { code.hasPrefix("M") ? "MEP" : "SVP" }

    /// The number in one line of text: "058/102", "TG05/TG30", "045/SV-P",
    /// "SWSH001", "SVP 045". Common misreads (O for 0, l for 1) are fixed in
    /// the digits. A bare number with no slash or promo prefix is not taken:
    /// it is usually HP or damage.
    static func number(in rawText: String, japanese: Bool = false) -> (number: String, total: String?)? {
        let text = ScanText.cleanNumberText(rawText)
        // Japanese promo: 045/SV-P, 001/S-P, 123/SM-P.
        if let match = ScanText.groups(#"(?<![0-9])([0-9]{3})\s*/\s*([A-Z]{1,4}-?P)(?![A-Z])"#, in: text) {
            let code = match[1]
            return (match[0], code.contains("-") ? code : "\(code.dropLast())-P")
        }
        // Subsets: TG05/TG30, GG01/GG70, SV001/SV122, RC1/RC32, H1/H32.
        if let match = ScanText.groups(#"(?<![A-Z0-9])([A-Z]{1,3}) ?([0-9]{1,3})\s*/\s*([A-Z]{1,3}) ?([0-9]{1,3})(?![0-9])"#, in: text) {
            return (match[0] + match[1], match[2] + match[3])
        }
        // Plain: 58/102, 199/165, 006/165.
        if let match = ScanText.groups(#"(?<![A-Z0-9])([0-9]{1,3})\s*/\s*([0-9]{2,3})(?![0-9])"#, in: text) {
            return (match[0], match[1])
        }
        // "SM8b" is a set code on a Japanese card, not promo number 8.
        guard !japanese else { return nil }
        // English promos: SVP 045, "GSVPEN 045", MEP EN 100.
        if let match = ScanText.groups(promoCode + "(?: ?[A-Z]{1,2})?[^A-Z0-9/]{0,3}" + promoDigits, in: text) {
            return (match[1].replacingOccurrences(of: "T", with: "1"), promoSet(match[0]))
        }
        // SWSH001, SM01, XY01, BW01, DP01, HGSS01.
        if let match = ScanText.groups("(?<![A-Z])(SWS[H4]|[HN]GSS|SM|XY|BW|DP) ?-? ?" + promoDigits, in: text) {
            let code = match[0].hasPrefix("SWS") ? "SWSH" : match[0].hasSuffix("GSS") ? "HGSS" : match[0]
            return (code + match[1].replacingOccurrences(of: "T", with: "1"), nil)
        }
        return nil
    }

    // MARK: Name

    /// Lines that could be the card's name, likeliest first: the biggest text
    /// near the top that isn't a stage, HP, a card type or an evolution line.
    static func names(in lines: [OCRLine]) -> [NameLine] {
        let candidates = lines.compactMap { line in cleanName(line.text).map { NameLine(name: $0, box: line.box) } }
        let top = candidates.filter { $0.box.minY < 0.3 }
        return (top.isEmpty ? candidates : top).sorted(by: NameLine.before)
    }

    static func name(in lines: [OCRLine]) -> String? { names(in: lines).first?.name }

    /// The same for a Japanese card: lines near the top with Japanese text.
    static func japaneseNames(in lines: [OCRLine]) -> [NameLine] {
        lines.filter { $0.box.minY < 0.3 }
            .compactMap { line in cleanJapaneseName(line.text).map { NameLine(name: $0, box: line.box) } }
            .sorted(by: NameLine.before)
    }

    /// "たね ニャースCX" -> "ニャースex"; "リザードン¥.60" -> "リザードン";
    /// "HP70円", "1進化", "ストライクから進化" -> nil.
    static func cleanJapaneseName(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ScanText.replacing(#"^(?:たね|[12]進化|[HN]P\s*[0-9OoIl]{2,3}.?$)\s*"#, in: text) { _ in "" }
        guard !ScanText.matches("進化$|から.*[進化]|全国図|NO[.]", in: text.uppercased()) else { return nil }
        // Up to the last Japanese letter, with an owner's or Mega letter in front ("N", "R", "M"), then the ending.
        let japanese = "[ぁ-ヿ一-鿿々]"
        guard let parts = ScanText.groups("^[^A-Za-zぁ-ヿ一-鿿]{0,2}([A-Z]{0,3}\(japanese)(?:.*\(japanese))?[♀♂]?)(.*)$", in: text) else {
            return nil
        }
        let stem = parts[0].trimmingCharacters(in: .whitespaces)
        guard stem.count > 1, !ScanText.nonNames.contains(stem) else { return nil }
        return stem + ending(parts[1])
    }

    /// The ending after a Japanese name, from its logo's usual misreads.
    private static func ending(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespaces).uppercased()
        let endings = [("^V.?AX", "VMAX"), ("^V.?STAR", "VSTAR"), ("^V(?![A-Z])", "V"), ("^GX", "GX"),
                       ("^.{0,2}REAK", "BREAK"), ("^[EC]X?(?![A-Z])", "ex")]
        return endings.first { ScanText.matches($0.0, in: text) }?.1 ?? ""
    }

    /// The name part of a header line, or nil when the line is not a name:
    /// "BASIC Pikachu 60 HP" -> "Pikachu"; "STAGE 1" -> nil; "Evolves from Pichu" -> nil.
    static func cleanName(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // HP in either order, with or without a space: "HP60", "60 HP", "HP 60".
        text = ScanText.replacing(#"\bHP\s*[0-9OoIl]{2,3}\b|\b[0-9OoIl]{2,3}\s*HP\b"#, in: text, options: .caseInsensitive) { _ in "" }
        // The same misread, with nothing else on the line: "HD7O€".
        if ScanText.matches(#"^(?:H[PDF]|LH) ?[0-9OoZIl]{2,3}\W{0,2}$"#, in: text) { return nil }
        // Leading stage words that print on the same line as the name.
        let stages = #"^(basic|stage\s*[12z]|restored|level-up|baby|たね|[12]進化)\s*(?=\p{L})"#
        text = ScanText.replacing(stages, in: text, options: .caseInsensitive) { _ in "" }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters.subtracting(["'", "’", "."])))
        // The ending is a logo, often run into the name: "VaporeonV", "Blastoise CX".
        text = ScanText.replacing(#"(?<=[a-z]) ?(?:VMAX|VSTAR|V|GX|EX)$|(?<=[a-z]) [cCeE€©][xX]$"#, in: text) { ending in
            let ending = ending.trimmingCharacters(in: .whitespaces)
            return " " + (ending.count == 2 && ending != "GX" && ending != "EX" ? "ex" : ending)
        }
        // The GX logo is often read as a lone X: "Keldeo X", "DarkraiX".
        text = ScanText.replacing(#"(?<=[a-z]) ?X$"#, in: text) { _ in " GX" }
        let lowered = text.lowercased()
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        guard letters >= 2, Double(letters) >= Double(text.count) * 0.6 else { return nil }
        if ScanText.nonNames.contains(lowered) { return nil }
        if ScanText.nonNamePrefixes.contains(where: { lowered.hasPrefix($0) }) { return nil }
        return text
    }
}

/// Text helpers shared by the parser and the matcher.
enum ScanText {
    /// Lines that sit where a name could be but never are.
    static let nonNames: Set<String> = [
        "basic", "stage 1", "stage 2", "stage1", "stage2", "trainer", "supporter", "item", "stadium",
        "pokémon tool", "pokemon tool", "energy", "basic energy", "special energy", "tool", "pokémon", "pokemon",
        "ability", "poké-power", "poké-body", "tera", "ex", "v", "vmax", "vstar", "gx", "hp",
        "たね", "1進化", "2進化", "トレーナーズ", "サポート", "グッズ", "スタジアム", "ポケモンのどうぐ", "特性", "ワザ",
        // The same words as they are often misread.
        "たわ", "グッス", "タッズ",
    ]
    static let nonNamePrefixes = [
        "evolves from", "put ", "illus", "weakness", "resistance", "retreat", "©", "(c)", "pokémon tool",
        "pokemon tool", "trainer's", "you may", "this card", "once during", "attach", "search your",
        "draw ", "discard", "flip a coin", "your opponent", "進化", "から進化",
    ]

    /// "Pikachu (Cosmos Holo)" -> "Pikachu": what is printed as the name.
    static func printedName(_ name: String) -> String {
        replacing(#"\s*[\(\[].*$"#, in: name) { _ in "" }
    }

    static func hasJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0x4E00...0x9FFF).contains(scalar.value)
        }
    }

    /// Uppercases and fixes digits Vision misreads in number-like runs
    /// ("O58/1O2" -> "058/102") without touching letters in "SWSH" or "TG".
    static func cleanNumberText(_ raw: String) -> String {
        let text = raw.uppercased()
            .replacingOccurrences(of: "／", with: "/")
            .replacingOccurrences(of: "\\", with: "/")
        // A run of digits and look-alikes touching a slash or another digit.
        let digitRuns = #"[0-9OIL|]+(?=\s?/)|(?<=/)\s?[0-9OIL|]+|[0-9][0-9OIL|]*[OIL|]+[0-9OIL|]*|[OIL|]+[0-9][0-9OIL|]*"#
        return replacing(digitRuns, in: text) { run in
            String(run.map { char -> Character in
                switch char {
                case "O": "0"
                case "I", "L", "|": "1"
                default: char
                }
            })
        }
    }

    static func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    /// The capture groups of the first match of `pattern`, or nil.
    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }

    /// `text` with every match of `pattern` replaced by `transform(match)`.
    static func replacing(_ pattern: String, in text: String, options: NSRegularExpression.Options = [],
                          with transform: (String) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: transform(String(result[range])))
        }
        return result
    }

    /// "058" -> "58", "TG05" -> "TG5", "SWSH001" -> "SWSH1", "M-P" -> "MP".
    static func numberKey(_ number: String) -> String {
        let alnum = number.uppercased().filter { $0.isLetter || $0.isNumber }
        // Leading zeros of the digit run: after the start or a letter.
        return replacing(#"(?<![0-9])0+(?=[0-9])"#, in: alnum) { _ in "" }
    }

    /// The digits of a number as an Int: "SWSH001" -> 1, "TG05" -> 5.
    static func numberValue(_ number: String) -> Int? {
        Int(number.filter(\.isNumber))
    }
}
