import Foundation
import SwiftData

/// How a card you own looks: the usual grading ladder, best first.
enum CardCondition: String, CaseIterable, Identifiable, Codable, Sendable {
    case nearMint = "NM", lightlyPlayed = "LP", moderatelyPlayed = "MP", heavilyPlayed = "HP", damaged = "DMG"

    var id: String { rawValue }
    var short: String { rawValue }

    var title: String {
        switch self {
        case .nearMint: "Near Mint"
        case .lightlyPlayed: "Lightly Played"
        case .moderatelyPlayed: "Moderately Played"
        case .heavilyPlayed: "Heavily Played"
        case .damaged: "Damaged"
        }
    }
}

/// A card you own (Chris, 2026-12-23): once, whatever pages show it. This list
/// decides what's owned. The owned marks on pages are kept in step with it by
/// `OwnedLibrary`, for the server and share links.
@Model
final class OwnedCard {
    @Attribute(.unique) var printingKey: String
    var cardData: Data
    /// False once it's marked wanted. Kept so the account and other devices
    /// hear about it, and so an old page can't bring it back.
    var isOwned: Bool
    var conditionRaw: String?
    /// The later change wins between devices. `unknownDate` for cards that
    /// were marked owned before this list existed.
    var editedAt: Date
    var needsSync: Bool = true

    static let unknownDate = Date(timeIntervalSince1970: 0)

    init(card: CardRef, isOwned: Bool = true, now: Date = .now) {
        printingKey = card.printingKey
        cardData = Self.encode(card)
        self.isOwned = isOwned
        editedAt = now
    }

    var card: CardRef? {
        get { try? JSONDecoder().decode(CardRef.self, from: cardData) }
        set { cardData = newValue.map(Self.encode) ?? Data() }
    }

    var condition: CardCondition? {
        get { conditionRaw.flatMap(CardCondition.init(rawValue:)) }
        set { conditionRaw = newValue?.rawValue }
    }

    /// Marks a local change.
    func touch(_ now: Date = .now) {
        editedAt = now
        needsSync = true
    }

    private static func encode(_ card: CardRef) -> Data {
        (try? JSONEncoder().encode(CardBank.stored(card))) ?? Data()
    }
}

/// The printings you own, for marking cards.
struct OwnedSet: Equatable, Sendable {
    private(set) var printings: Set<String> = []
    /// Card IDs owned in any printing.
    private(set) var ids: Set<String> = []

    init(_ printings: some Sequence<String> = [String]()) {
        for key in printings { insert(key) }
    }

    init(_ cards: some Sequence<OwnedCard>) {
        self.init(cards.lazy.filter(\.isOwned).map(\.printingKey))
    }

    mutating func insert(_ key: String) {
        printings.insert(key)
        // A printing's key is "id" or "id#printing" (`CardRef.printingKey`).
        ids.insert(String(key.prefix { $0 != "#" }))
    }

    /// A card with no printing named is owned in any printing. A named
    /// printing, as in a Master set, only counts when you own that one.
    func covers(_ card: CardRef) -> Bool {
        printings.contains(card.printingKey) || (card.variant == nil && ids.contains(card.id))
    }
}

/// Copies counted per printing before 2026-12-23. MyBinder no longer counts
/// copies; the numbers stay on the phone, unused, and `OwnedLibrary` takes the
/// condition over.
@Model
final class OwnedCopies {
    @Attribute(.unique) var printingKey: String
    var quantity: Int
    var conditionRaw: String?
    var updatedAt: Date

    init(printingKey: String, quantity: Int = 1, condition: CardCondition? = nil, now: Date = .now) {
        self.printingKey = printingKey
        self.quantity = max(1, quantity)
        conditionRaw = condition?.rawValue
        updatedAt = now
    }
}
