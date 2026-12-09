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
}

/// A snapshot of the card a slot points at. Stored with the slot so a page
/// still renders offline and if the catalog changes (PRD Q28).
struct CardRef: Codable, Hashable, Identifiable, Sendable {
    /// Catalog card ID. Phase 1 uses TCGdex-style fixture IDs; Phase 2 maps
    /// these to internal IDs.
    let id: String
    let name: String
    let setName: String
    let number: String
    let language: CardLanguage
    var rarity: String?
    /// TCGdex image base URL without extension, e.g. `https://assets.tcgdex.net/en/base/base1/4`.
    var imageBase: String?

    /// 245x337 thumbnail for grids, lists and the builder (PRD Q30).
    var thumbnailURL: URL? { imageURL(quality: "low") }
    /// 600x825 image for card detail only (PRD Q30).
    var detailImageURL: URL? { imageURL(quality: "high") }

    private func imageURL(quality: String) -> URL? {
        guard let imageBase, !imageBase.isEmpty else { return nil }
        return URL(string: "\(imageBase)/\(quality).webp")
    }

    /// "Charizard · Base Set #4"
    var subtitle: String { "\(setName) #\(number)" }
}
