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

/// Owned library (PRD v1.4 K3): how many copies of one printing you have and
/// their condition. It belongs to the library, not to a pocket: a pocket stays
/// a single Owned or Wanted card, and nothing here shows on a page.
///
/// On this phone only (SwiftData, no sync yet). A new model, so stores from
/// before it open as they are, with no records: every owned card then counts
/// one copy per owned pocket and has no condition, as before.
@Model
final class OwnedCopies {
    @Attribute(.unique) var printingKey: String
    /// Copies you have in all; never fewer than the pockets it's owned in.
    var quantity: Int
    var conditionRaw: String?
    var updatedAt: Date

    init(printingKey: String, quantity: Int = 1, condition: CardCondition? = nil, now: Date = .now) {
        self.printingKey = printingKey
        self.quantity = max(1, quantity)
        conditionRaw = condition?.rawValue
        updatedAt = now
    }

    var condition: CardCondition? {
        get { conditionRaw.flatMap(CardCondition.init(rawValue:)) }
        set { conditionRaw = newValue?.rawValue }
    }
}

/// What the library knows about a printing, as plain values for the views.
struct CopiesRecord: Hashable, Sendable {
    var quantity: Int
    var condition: CardCondition?

    /// Records keyed by printing.
    static func byPrinting(_ all: [OwnedCopies]) -> [String: CopiesRecord] {
        Dictionary(all.map { ($0.printingKey, CopiesRecord(quantity: $0.quantity, condition: $0.condition)) }) { first, _ in first }
    }

    /// Copies shown for a printing owned in `pockets` pockets: the recorded
    /// count, but never fewer than the pockets holding it.
    static func copies(recorded: Int?, pockets: Int) -> Int {
        max(recorded ?? 0, pockets, pockets > 0 ? 1 : 0)
    }
}

/// Reads and saves `OwnedCopies`.
@MainActor
struct OwnedCopiesStore {
    let context: ModelContext

    func records() -> [String: CopiesRecord] {
        CopiesRecord.byPrinting((try? context.fetch(FetchDescriptor<OwnedCopies>())) ?? [])
    }

    func record(for card: CardRef) -> CopiesRecord? { records()[card.printingKey] }

    /// Saves the count and condition. Back to one copy with no condition
    /// removes the record, so the library stays as it was.
    func save(_ record: CopiesRecord, for card: CardRef, pockets: Int) {
        let key = card.printingKey
        let quantity = CopiesRecord.copies(recorded: record.quantity, pockets: pockets)
        var descriptor = FetchDescriptor<OwnedCopies>(predicate: #Predicate { $0.printingKey == key })
        descriptor.fetchLimit = 1
        let existing = try? context.fetch(descriptor).first
        if quantity <= max(pockets, 1), record.condition == nil {
            if let existing { context.delete(existing) }
        } else if let existing {
            existing.quantity = quantity
            existing.condition = record.condition
            existing.updatedAt = .now
        } else {
            context.insert(OwnedCopies(printingKey: key, quantity: quantity, condition: record.condition))
        }
        try? context.save()
    }
}
