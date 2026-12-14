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
/// card in another printing from the wishlist. The caller's `feedback` is the
/// only state: it stays set while the toast shows and clears when it goes, so
/// the toast survives the screen under it changing (scan review -> camera).
private struct OwnedMoveFeedbackModifier: ViewModifier {
    @Binding var feedback: OwnedMoveFeedback?
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .undoToast(toast) {
                if let feedback { OwnedMoves(context: context).undo(feedback.move) }
            }
            .confirmationDialog(
                "Also take \(feedback?.name ?? feedback?.card.name ?? "this card") off your wishlist?",
                isPresented: askingLoose,
                titleVisibility: .visible
            ) {
                Button("Remove from wishlist") {
                    guard var current = feedback else { return }
                    current.move.removed += OwnedMoves(context: context).removeItems(current.move.looseItemIDs)
                    current.move.looseItemIDs = []
                    feedback = current
                }
                Button("Keep it", role: .cancel) {
                    feedback?.move.looseItemIDs = []
                }
            } message: {
                Text("Your wishlist has it in another printing.")
            }
    }

    /// The toast for the current feedback; dismissing it ends the feedback.
    private var toast: Binding<UndoToastContent?> {
        Binding {
            guard let feedback, let message = feedback.message else { return nil }
            return UndoToastContent(id: feedback.id, message: message)
        } set: { newValue in
            if newValue == nil { feedback = nil }
        }
    }

    private var askingLoose: Binding<Bool> {
        Binding {
            !(feedback?.move.looseItemIDs.isEmpty ?? true)
        } set: { shown in
            if !shown, feedback?.message == nil { feedback = nil }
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
