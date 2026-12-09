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
}
