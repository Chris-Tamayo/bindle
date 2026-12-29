import Foundation

enum CardLanguage: String, Codable, CaseIterable, Sendable, Identifiable {
    case en, ja

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .en: "EN"
        case .ja: "JP"
        }
    }

    /// "EN", "JP", or "EN + JP" for a page that mixes them; empty for none.
    static func label(for languages: some Collection<CardLanguage>) -> String {
        allCases.filter(languages.contains).map(\.shortLabel).joined(separator: " + ")
    }
}

/// A snapshot of the card a slot points at. Stored with the slot so a page
/// still renders offline and if the catalog changes (PRD Q28).
struct CardRef: Codable, Hashable, Identifiable, Sendable {
    /// Catalog card ID: the backend's internal UUID for catalog cards, or the
    /// TCGdex ID for bundled fixtures.
    let id: String
    /// TCGdex ID, kept as a mapping (PRD: Card data). Nil in pages saved
    /// before Phase 2, where `id` is the TCGdex ID.
    var tcgdexId: String?
    let name: String
    let setName: String
    let number: String
    let language: CardLanguage
    var rarity: String?
    /// Image base URL without size or extension. Either TCGdex
    /// (`https://assets.tcgdex.net/en/base/base1/4`), a TCGplayer product
    /// (`https://tcgplayer-cdn.tcgplayer.com/product/735176`), used for
    /// Japanese cards and English cards TCGdex has no image for, or
    /// CardCorpus (`https://img.cardcorpus.com/s1/<id>`) when neither has one.
    var imageBase: String?
    /// The printing this slot holds (`CardVariant`), or nil for any printing.
    var variant: String?
    /// Every printing the catalog knows for this card. Only on catalog
    /// results, never stored in a slot.
    var variants: [String]?
    /// The name printed on a Japanese card ("リザードンex"), for matching scans.
    /// Only on catalog results, never stored in a slot.
    var nameJa: String?

    /// 245x337 thumbnail for grids, lists and the builder (PRD Q30).
    var thumbnailURL: URL? { imageURL(quality: "low") }
    /// 600x825 image for card detail only (PRD Q30).
    var detailImageURL: URL? { imageURL(quality: "high") }

    private func imageURL(quality: String) -> URL? {
        Self.imageURL(base: imageBase, quality: quality)
    }

    /// Card image URL for an image base, from TCGdex, the TCGplayer CDN or CardCorpus.
    /// `quality` is "low" (grids) or "high" (card detail).
    static func imageURL(base imageBase: String?, quality: String) -> URL? {
        guard let imageBase, !imageBase.isEmpty else { return nil }
        if imageBase.hasPrefix(tcgplayerImagePrefix) {
            // 400w for grids; "in_1000x1000" is the largest size the CDN serves (about 716x1000).
            return URL(string: "\(imageBase)_\(quality == "low" ? "400w" : "in_1000x1000").jpg")
        }
        if imageBase.hasPrefix(cardCorpusImagePrefix) {
            // The width goes before the picture's id.
            let id = imageBase.dropFirst(cardCorpusImagePrefix.count)
            return URL(string: "\(cardCorpusImagePrefix)\(quality == "low" ? 480 : 960)/\(id).avif")
        }
        return URL(string: "\(imageBase)/\(quality).webp")
    }

    /// True for a card photo from TCGplayer, which shows BREAK and LEGEND
    /// cards lying on their side. TCGdex stands every card upright.
    static func isTCGplayerPhoto(_ url: URL) -> Bool { url.absoluteString.hasPrefix(tcgplayerImagePrefix) }

    private static let tcgplayerImagePrefix = "https://tcgplayer-cdn.tcgplayer.com/product/"
    private static let cardCorpusImagePrefix = "https://img.cardcorpus.com/s1/"

    /// TCGdex ID whether or not this card came from the backend.
    var providerId: String { tcgdexId ?? id }

    /// "Base Set #4", or "Pokemon Jungle" for a card printed without a number.
    var subtitle: String {
        let base = number.isEmpty ? setName : "\(setName) #\(number)"
        return variantLabel.map { "\(base) · \($0)" } ?? base
    }

    /// "Base Set · 4", or the set alone for a card printed without a number.
    var setAndNumber: String {
        number.isEmpty ? setName : "\(setName) · \(number)"
    }

    /// The set name for narrow places, such as a card in the search grid.
    var shortSetName: String { Self.shortSetName(setName) }

    /// Tournament sets start with the same long words, so a cut-off name would
    /// hide which one it is: "2019 World Championships Deck: Fire Box" is
    /// "Fire Box, Worlds 2019", and "Play! Pokémon Prize Pack Series Two" is
    /// "Prize Pack Series Two". Every other name stays as it is.
    static func shortSetName(_ name: String) -> String {
        if let deck = name.wholeMatch(of: #/(\d{4}) World Championships Deck: (.+)/#) {
            return "\(deck.2), Worlds \(deck.1)"
        }
        let organizer = "Play! Pokémon "
        return name.hasPrefix(organizer) ? String(name.dropFirst(organizer.count)) : name
    }

    /// "#4" for page titles, or the card's name when it has no number
    /// (vintage Japanese sets).
    var shortLabel: String {
        number.isEmpty ? name : "#\(number)"
    }

    /// Rarity to show, or nil. TCGdex sends the word "None" for cards
    /// without a rarity, which shouldn't appear on screen.
    var displayRarity: String? {
        guard let value = rarity?.trimmingCharacters(in: .whitespaces),
              !value.isEmpty, value.caseInsensitiveCompare("None") != .orderedSame else { return nil }
        return value
    }
}
