import Foundation

/// Supported pocket layouts (PRD: Pages): 2x2, 3x3, 4 across x 3 down (Vault X) and 4x4.
enum PageLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case pocket4
    case pocket9
    case pocket12
    case pocket16

    static let `default` = PageLayout.pocket9

    var id: String { rawValue }
    var rows: Int {
        switch self {
        case .pocket4: 2
        case .pocket9, .pocket12: 3
        case .pocket16: 4
        }
    }
    var columns: Int {
        switch self {
        case .pocket4: 2
        case .pocket9: 3
        case .pocket12, .pocket16: 4
        }
    }
    var capacity: Int { rows * columns }
    var title: String { "\(capacity)-pocket" }
}

enum SlotState: String, Codable, Sendable {
    case empty, wanted, owned
}

/// One pocket. Invariant: `card == nil` exactly when `state == .empty`.
struct Slot: Codable, Hashable, Sendable {
    private(set) var card: CardRef?
    private(set) var state: SlotState

    static let empty = Slot(card: nil, state: .empty)

    init(card: CardRef?, state: SlotState) {
        if var card {
            // A slot holds one printing; the catalog's printing list isn't stored.
            card.variants = nil
            card.nameJa = nil
            self.card = card
            self.state = state == .empty ? .wanted : state
        } else {
            self.card = nil
            self.state = .empty
        }
    }

    var isEmpty: Bool { card == nil }
}

/// Page progress for the builder's thin progress line and binder lists.
struct PageProgress: Equatable, Sendable {
    let owned: Int
    let wanted: Int
    let capacity: Int

    var filled: Int { owned + wanted }
    /// Owned share of non-empty slots, 0...1. Zero for an empty page.
    var fractionOwned: Double { filled == 0 ? 0 : Double(owned) / Double(filled) }
    var isComplete: Bool { filled > 0 && wanted == 0 }
    /// "7/9 owned"
    var label: String { "\(owned)/\(filled) owned" }

    /// Builder headline, against every pocket on the page: "6 of 9 owned".
    var pageLabel: String { "\(owned) of \(capacity) owned" }
    /// "2 needed · 1 open pocket"
    var remainingLabel: String {
        let open = capacity - filled
        var parts: [String] = []
        if wanted > 0 { parts.append("\(wanted) needed") }
        if open > 0 { parts.append("\(open) open pocket\(open == 1 ? "" : "s")") }
        return parts.isEmpty ? "Complete" : parts.joined(separator: " · ")
    }
    /// Owned share of all pockets, 0...1, for the builder's bar.
    var fractionOfPage: Double { capacity == 0 ? 0 : Double(owned) / Double(capacity) }
}

/// Pure, testable page-grid rules. SwiftUI views and SwiftData models call
/// into this; no business rules live in views (PRD: repository structure).
struct PageGrid: Codable, Hashable, Sendable {
    private(set) var layout: PageLayout
    private(set) var slots: [Slot]

    init(layout: PageLayout = .default, slots: [Slot] = []) {
        self.layout = layout
        var normalized = Array(slots.prefix(layout.capacity))
        normalized += Array(repeating: .empty, count: layout.capacity - normalized.count)
        self.slots = normalized
    }

    var progress: PageProgress {
        PageProgress(
            owned: slots.filter { $0.state == .owned }.count,
            wanted: slots.filter { $0.state == .wanted }.count,
            capacity: layout.capacity
        )
    }

    var cards: [CardRef] { slots.compactMap(\.card) }

    // MARK: Slot actions

    /// Adds or replaces the card in a slot. New cards start wanted.
    mutating func setCard(_ card: CardRef, at index: Int, state: SlotState = .wanted) {
        guard slots.indices.contains(index) else { return }
        slots[index] = Slot(card: card, state: state == .empty ? .wanted : state)
    }

    mutating func markOwned(at index: Int) { setState(.owned, at: index) }
    mutating func markWanted(at index: Int) { setState(.wanted, at: index) }

    mutating func clear(at index: Int) {
        guard slots.indices.contains(index) else { return }
        slots[index] = .empty
    }

    /// Moves a card. Dropping onto a filled slot swaps the two.
    mutating func move(from source: Int, to destination: Int) {
        guard slots.indices.contains(source), slots.indices.contains(destination), source != destination else { return }
        slots.swapAt(source, destination)
    }

    private mutating func setState(_ state: SlotState, at index: Int) {
        guard slots.indices.contains(index), let card = slots[index].card else { return }
        slots[index] = Slot(card: card, state: state)
    }

    // MARK: Layout changes

    /// Number of cards that would be removed by switching to `newLayout`.
    /// The UI must warn and confirm when this is above zero (PRD: Pages).
    func cardsLost(changingTo newLayout: PageLayout) -> Int {
        cardsRemoved(changingTo: newLayout).count
    }

    /// The cards that `changeLayout(to:)` would drop, so the warning can name them.
    func cardsRemoved(changingTo newLayout: PageLayout) -> [CardRef] {
        var copy = self
        copy.changeLayout(to: newLayout)
        var remaining = copy.cards.map(\.id)
        return cards.filter { card in
            if let index = remaining.firstIndex(of: card.id) {
                remaining.remove(at: index)
                return false
            }
            return true
        }
    }

    /// The confirmation shown before a size change that moves cards to the
    /// card bank (they're never dropped).
    func layoutWarning(changingTo newLayout: PageLayout) -> String {
        let moved = cardsRemoved(changingTo: newLayout).map(\.name)
        let names = ListFormatter.localizedString(byJoining: moved)
        let verb = moved.count == 1 ? "doesn't" : "don't"
        return "\(names) \(verb) fit on a \(newLayout.title) page and will move to the card bank."
    }

    /// Changes layout, preserving cards where possible: cards keep their
    /// position if it still exists, overflow cards move into the first free
    /// pockets, and only what still doesn't fit is dropped (last ones first).
    mutating func changeLayout(to newLayout: PageLayout) {
        guard newLayout != layout else { return }
        var result = Array(repeating: Slot.empty, count: newLayout.capacity)
        var overflow: [Slot] = []
        for (index, slot) in slots.enumerated() where !slot.isEmpty {
            if index < newLayout.capacity {
                result[index] = slot
            } else {
                overflow.append(slot)
            }
        }
        for slot in overflow {
            guard let free = result.firstIndex(where: \.isEmpty) else { break }
            result[free] = slot
        }
        layout = newLayout
        slots = result
    }

    // MARK: Copying

    /// A duplicate of this page's grid with the same cards and states.
    func duplicated() -> PageGrid { self }

    /// Someone else's page saved into your binder: same cards, all wanted,
    /// even the ones the creator owned (PRD: Save/copy).
    func savedCopy() -> PageGrid {
        var copy = self
        for index in slots.indices where slots[index].state == .owned {
            copy.markWanted(at: index)
        }
        return copy
    }
}
