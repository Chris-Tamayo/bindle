import Foundation

/// A printing of a card: normal, holo, reverse holo and so on (PRD v1.4 B).
/// Keys are ours, not the provider's, so the catalog can map TCGdex or
/// TCGplayer printings onto the same names.
enum CardVariant {
    static let normal = "normal"
    static let holo = "holo"
    static let reverse = "reverse"
    static let pokeBallReverse = "reverse-pokeball"
    static let masterBallReverse = "reverse-masterball"
    static let firstEdition = "first-edition"
    static let wPromo = "w-promo"

    /// Printings pulled from booster packs: what a Master set collects.
    static let fromPacks: [String] = [normal, holo, reverse, pokeBallReverse, masterBallReverse, firstEdition]
    /// Printings released outside packs (stamped promos and the like): Grand Master only.
    static let outsidePacks: [String] = [wPromo]

    static func label(_ key: String) -> String {
        switch key {
        case normal: "Normal"
        case holo: "Holo"
        case reverse: "Reverse Holo"
        case pokeBallReverse: "Poké Ball Reverse"
        case masterBallReverse: "Master Ball Reverse"
        case firstEdition: "1st Edition"
        case wPromo: "W Promo"
        default: key.split(separator: "-").map { $0.capitalized }.joined(separator: " ")
        }
    }

    /// Display and set order: the known printings first, then anything else by name.
    static func sorted(_ keys: some Sequence<String>) -> [String] {
        let known = fromPacks + outsidePacks
        return Array(Set(keys)).sorted { lhs, rhs in
            switch (known.firstIndex(of: lhs), known.firstIndex(of: rhs)) {
            case let (left?, right?): left < right
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): lhs < rhs
            }
        }
    }
}

/// How complete a master set is meant to be (PRD v1.4 B).
enum SetTier: String, CaseIterable, Identifiable, Codable, Sendable {
    /// One of every numbered card, secret rares included.
    case standard
    /// Every printing pulled from booster packs.
    case master
    /// Every catalogued printing, from packs or not.
    case grandMaster

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .master: "Master"
        case .grandMaster: "Grand Master"
        }
    }

    /// What the tier includes, so progress is never misleading.
    var summary: String {
        switch self {
        case .standard: "One of every numbered card, secret rares included. Any printing counts."
        case .master: "Every printing from booster packs: normal, holo, reverse holo, and Poké Ball, "
            + "Master Ball and 1st Edition printings where the set has them."
        case .grandMaster: "Every printing we have data for, including stamped promos released outside packs."
        }
    }

    /// Tiers up to and including this one, for side-by-side progress.
    var included: [SetTier] { Self.allCases.filter { $0 <= self } }

    /// The printings of one card this tier collects. Nil means "any printing".
    /// A card with no printing data gets one slot, so nothing goes missing.
    func printings(of card: CardRef) -> [String?] {
        guard self != .standard else { return [nil] }
        let known = CardVariant.sorted(card.variants ?? [])
        let wanted = self == .master ? known.filter(CardVariant.fromPacks.contains) : known
        return wanted.isEmpty ? [nil] : wanted
    }

    /// A set's cards laid out for this tier: each card once per printing, in set order.
    /// A set of decks (Trading Card Game Classic) numbers each deck from 1, so
    /// sorting by number would mix them: it keeps the catalog's order.
    func slots(for cards: [CardRef]) -> [CardRef] {
        (CardRef.shareNumbers(cards) ? cards : CardRef.inSetOrder(cards)).flatMap { card in
            printings(of: card).map { card.printing($0) }
        }
    }

    /// True when the catalog knows any card's printings, so Master and Grand
    /// Master mean more than Standard.
    static func hasPrintingData(_ cards: [CardRef]) -> Bool {
        cards.contains { !($0.variants ?? []).isEmpty }
    }
}

extension SetTier: Comparable {
    static func < (lhs: SetTier, rhs: SetTier) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

extension CardRef {
    /// This card as one printing, for a slot. Drops the catalog's printing list.
    func printing(_ variant: String?) -> CardRef {
        var copy = self
        copy.variant = variant
        copy.variants = nil
        copy.nameJa = nil
        return copy
    }

    /// "Reverse Holo", or nil for any printing.
    var variantLabel: String? { variant.map(CardVariant.label) }

    /// One key per printing, for prices and wishlist matching: the same card
    /// in two printings is two things to buy.
    var printingKey: String { variant.map { "\(id)#\($0)" } ?? id }
}
