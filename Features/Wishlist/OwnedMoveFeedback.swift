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

    /// "Moved Charizard ex to Owned", "Marked Charizard ex owned on 3 pages", or
    /// "Marked Charizard ex wanted". Nil when only the pocket the user is
    /// looking at became owned.
    var message: String? {
        if !move.disowned.isEmpty {
            // On no page, nothing wants it either.
            if move.pages == 0 { return "Took \(displayName) out of Owned" }
            return "Marked \(displayName) wanted" + (move.pages > 1 ? " on \(move.pages) pages" : "")
        }
        if !move.removed.isEmpty { return "Moved \(displayName) to Owned" }
        if move.pages > 1 { return "Marked \(displayName) owned on \(move.pages) pages" }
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
            .confirmSheet(item: askingLoose) { asked in
                ConfirmPrompt(
                    title: "Also take \(asked.name ?? asked.card.name) off your wishlist?",
                    message: "Your wishlist has it in another printing.",
                    actions: [ConfirmAction("Remove from wishlist") {
                        // The sheet is gone, so `feedback` no longer lists the loose items.
                        var current = asked
                        current.move.removed += OwnedMoves(context: context).removeItems(asked.move.looseItemIDs)
                        current.move.looseItemIDs = []
                        feedback = current
                    }],
                    cancelTitle: "Keep it"
                )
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

    /// Closing the sheet any way but "Remove" keeps the wishlist as it is.
    private var askingLoose: Binding<OwnedMoveFeedback?> {
        Binding {
            guard let feedback, !feedback.move.looseItemIDs.isEmpty else { return nil }
            return feedback
        } set: { shown in
            guard shown == nil else { return }
            if feedback?.message == nil { feedback = nil } else { feedback?.move.looseItemIDs = [] }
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
