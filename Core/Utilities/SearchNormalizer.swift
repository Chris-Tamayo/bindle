import Foundation

/// Forgiving search text: case, accents and punctuation are ignored, so
/// "flabebe" finds "Flabébé" and "mr mime" finds "Mr. Mime" (PRD: Card picker).
/// Mirrors `public.normalize_search_text` on the backend.
enum SearchNormalizer {
    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        // Punctuation is dropped, not spaced, matching the backend ("Ho-Oh" -> "hooh").
        let kept = folded.lowercased().unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) || CharacterSet.whitespaces.contains(scalar)
        }
        return String(String.UnicodeScalarView(kept))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// True if every word of `query` is a prefix of some word in `text`,
    /// or the whole query appears as a substring.
    static func matches(_ query: String, in text: String) -> Bool {
        let normalizedQuery = normalize(query)
        guard !normalizedQuery.isEmpty else { return true }
        let normalizedText = normalize(text)
        if normalizedText.contains(normalizedQuery) { return true }
        let words = normalizedText.split(separator: " ")
        return normalizedQuery.split(separator: " ").allSatisfy { term in
            words.contains { $0.hasPrefix(term) }
        }
    }

    /// True if `name` is a close fuzzy match for `query`, so typos like "entie"
    /// still find Entei. Mirrors the backend's pg_trgm rule in `search_cards`:
    /// `similarity > 0.3` or `word_similarity > 0.45` (word similarity is
    /// approximated per word of the name).
    static func isFuzzyMatch(_ query: String, name: String) -> Bool {
        let normalizedQuery = normalize(query)
        guard normalizedQuery.count >= 3 else { return false }
        let normalizedName = normalize(name)
        let queryGrams = trigrams(normalizedQuery)
        let nameGrams = trigrams(normalizedName)
        guard !queryGrams.isEmpty, !nameGrams.isEmpty else { return false }

        let similarity = Double(queryGrams.intersection(nameGrams).count) / Double(queryGrams.union(nameGrams).count)
        if similarity > 0.3 { return true }
        let wordSimilarity = normalizedName.split(separator: " ").map { word in
            Double(queryGrams.intersection(trigrams(String(word))).count) / Double(queryGrams.count)
        }.max() ?? 0
        return wordSimilarity > 0.45
    }

    /// pg_trgm-style trigrams: each word padded with two leading spaces and one trailing.
    static func trigrams(_ normalized: String) -> Set<String> {
        var grams = Set<String>()
        for word in normalized.split(separator: " ") {
            let chars = Array("  \(word) ")
            for index in 0...(chars.count - 3) {
                grams.insert(String(chars[index..<index + 3]))
            }
        }
        return grams
    }
}
