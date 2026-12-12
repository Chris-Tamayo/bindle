import SwiftData
import SwiftUI

/// A card just became owned, and what that took off the wishlist.
struct OwnedMoveFeedback: Identifiable, Equatable {
    let id = UUID()
    let card: CardRef
    var move: OwnedMove
    /// "3 cards" when several became owned at once; the card's name otherwise.
    var name: String?

    private var displayName: String { name ?? card.name }

    /// "Moved Charizard ex to Owned", or "Marked Charizard ex owned on Kanto 1".
    var message: String? {
        if !move.removed.isEmpty { return "Moved \(displayName) to Owned" }
        if let slot = move.ownedSlots.first { return "Marked \(displayName) owned on \(slot.pageTitle)" }
        return nil
    }
}

/// Shows the Undo toast for an owned move, and asks before removing the same
/// card in another printing from the wishlist.
private struct OwnedMoveFeedbackModifier: ViewModifier {
    @Binding var feedback: OwnedMoveFeedback?
    @Environment(\.modelContext) private var context
    @State private var toast: UndoToastContent?
    @State private var shown: OwnedMoveFeedback?
    @State private var askingLoose = false

    func body(content: Content) -> some View {
        content
            .undoToast($toast) {
                if let shown { OwnedMoves(context: context).undo(shown.move) }
                shown = nil
            }
            .onChange(of: feedback) { _, new in
                guard let new else { return }
                shown = new
                feedback = nil
                toast = new.message.map { UndoToastContent(message: $0) }
                askingLoose = !new.move.looseItemIDs.isEmpty
            }
            .confirmationDialog(
                "Also take \(shown?.name ?? shown?.card.name ?? "this card") off your wishlist?",
                isPresented: $askingLoose,
                titleVisibility: .visible
            ) {
                Button("Remove from wishlist") {
                    guard var current = shown else { return }
                    current.move.removed += OwnedMoves(context: context).removeItems(current.move.looseItemIDs)
                    current.move.looseItemIDs = []
                    shown = current
                    toast = current.message.map { UndoToastContent(message: $0) }
                }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("Your wishlist has it in another printing.")
            }
    }
}

extension View {
    /// Undo toast and printing question after a card becomes owned.
    func ownedMoveFeedback(_ feedback: Binding<OwnedMoveFeedback?>) -> some View {
        modifier(OwnedMoveFeedbackModifier(feedback: feedback))
    }
}

extension OwnedMoves {
    /// Cards added as owned leave the wishlist; feedback when anything moved or needs asking.
    func feedback(forOwned cards: [CardRef]) -> OwnedMoveFeedback? {
        guard let first = cards.first else { return nil }
        let move = cardsBecameOwned(cards)
        guard !move.removed.isEmpty || !move.looseItemIDs.isEmpty else { return nil }
        return OwnedMoveFeedback(card: first, move: move, name: cards.count == 1 ? nil : "\(cards.count) cards")
    }
}
