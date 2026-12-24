import Foundation

/// Every name printed on a card in the catalog, to correct ones the camera
/// read nearly right: "Palatin" is Palafin, "ハキキシリ" is ハギギシリ. The list is
/// `Resources/Names/card-names.txt`, rebuilt by `scripts/card-names.py`.
struct CardNames: Sendable {
    static let shared: CardNames = {
        guard let url = Bundle.main.url(forResource: "card-names", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return CardNames([]) }
        return CardNames(text.split(separator: "\n").map(String.init))
    }()

    /// The names, without endings like "ex", by how they compare.
    private var byKey: [String: [String]] = [:]
    /// The same keys by length, so only names of about the right length are compared.
    private var byLength: [Int: [[Character]]] = [:]

    init(_ names: [String]) {
        var seen = Set<String>()
        for name in names {
            let plain = Self.split(name).name
            guard seen.insert(plain).inserted else { continue }
            let key = Self.key(plain)
            guard key.count > 1 else { continue }
            if byKey[key] == nil { byLength[key.count, default: []].append(Array(key)) }
            byKey[key, default: []].append(plain)
        }
    }

    /// Whether the name, whatever its ending, is on a card.
    func knows(_ name: String) -> Bool {
        let plain = Self.split(name).name
        return byKey[Self.key(plain)]?.contains { $0.lowercased() == plain.lowercased() } ?? false
    }

    /// The card name this was meant to be, keeping its ending: itself when it's
    /// one, else the one a letter or two away. Nil when none is close, or two are.
    func closest(to read: String) -> String? {
        let (plain, ending) = Self.split(read)
        if knows(plain) { return read }
        let key = Array(Self.key(plain))
        if let same = byKey[String(key)] {
            // Only marks or small letters differ: ウバー and ウパー.
            let letters = Array(plain)
            return same.min { Self.edits(Array($0), letters, most: 9) < Self.edits(Array($1), letters, most: 9) }.map { $0 + ending }
        }
        let most = Self.editsAllowed(key.count)
        guard most > 0 else { return nil }
        var best = most + 1
        var found: [[Character]] = []
        for length in (key.count - most)...(key.count + most) {
            for name in byLength[length] ?? [] {
                let edits = Self.edits(name, key, most: best)
                if edits < best {
                    best = edits
                    found = [name]
                } else if edits == best, edits <= most {
                    found.append(name)
                }
            }
        }
        guard found.count == 1, let names = byKey[String(found[0])], names.count == 1 else { return nil }
        return names[0] + ending
    }

    /// The longest card name inside a line that ran together with something
    /// else: "STAGLZ Blastoise e" has Blastoise in it.
    func inside(_ read: String) -> String? {
        let (plain, ending) = Self.split(read)
        let key = Array(Self.key(plain))
        let shortest = max(ScanText.hasJapanese(plain) ? 4 : 5, (key.count + 1) / 2)
        guard key.count > shortest else { return nil }
        for length in stride(from: key.count - 1, through: shortest, by: -1) {
            for start in 0...(key.count - length) {
                if let names = byKey[String(key[start..<(start + length)])] { return names[0] + ending }
            }
        }
        return nil
    }

    // MARK: Comparing

    /// "Blastoise ex" -> "Blastoise" and " ex"; "リザードンex" -> "リザードン" and "ex".
    private static func split(_ name: String) -> (name: String, ending: String) {
        let pattern = #"(?:(?<=[ぁ-ヿ一-鿿])| |-)(?:ex|EX|V|GX|VMAX|VSTAR|BREAK|LV\.X|V-UNION|LEGEND)$"#
        guard let range = name.range(of: pattern, options: .regularExpression) else { return (name, "") }
        return (String(name[..<range.lowerBound]), String(name[range]))
    }

    /// Letters that look alike become one: no case, spaces, punctuation or
    /// accents, no voicing marks on kana, small kana as large.
    static func key(_ name: String) -> String {
        let small = Array("ァィゥェォッャュョぁぃぅぇぉっゃゅょ"), large = Array("アイウエオツヤユヨあいうえおつやゆよ")
        let marks: Set<Unicode.Scalar> = ["\u{3099}", "\u{309A}"]
        let letters = CharacterSet.alphanumerics.subtracting(.nonBaseCharacters).union(CharacterSet(charactersIn: "ー"))
        let bare = name.precomposedStringWithCompatibilityMapping.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { letters.contains($0) && !marks.contains($0) }
        return String(String(String.UnicodeScalarView(bare)).map { character in
            small.firstIndex(of: character).map { large[$0] } ?? character
        })
    }

    /// Short names are too alike to correct.
    private static func editsAllowed(_ length: Int) -> Int {
        switch length {
        case ..<4: 0
        case ..<7: 1
        default: 2
        }
    }

    /// Letters to change, add or drop to turn one into the other, or
    /// `most + 1` once it takes more than `most`.
    private static func edits(_ one: [Character], _ other: [Character], most: Int) -> Int {
        guard abs(one.count - other.count) <= most else { return most + 1 }
        var row = Array(0...other.count)
        for (index, letter) in one.enumerated() {
            var diagonal = row[0]
            row[0] = index + 1
            for column in other.indices {
                let changed = diagonal + (letter == other[column] ? 0 : 1)
                diagonal = row[column + 1]
                row[column + 1] = min(changed, diagonal + 1, row[column] + 1)
            }
            if (row.min() ?? 0) > most { return most + 1 }
        }
        return row[other.count]
    }
}
