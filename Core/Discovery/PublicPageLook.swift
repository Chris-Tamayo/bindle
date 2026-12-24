import SwiftData
import SwiftUI

/// How other people's pages look on Discover, search and profiles: full color
/// for everyone by default, or with the cards the viewer owns highlighted
/// (Chris, 2026-12-23), as Discover's "My cards" does. A public page's own owned marks are its creator's, so
/// they are never shown as the viewer's.
struct PublicPageLook: Equatable, Sendable {
    /// The switch on an opened page. Remembered on this device.
    static let storageKey = "publicPage.highlightOwned"

    var highlightsOwned = false
    /// Catalog card IDs the viewer owns, in any printing. Only filled in while highlighting.
    var ownedIDs: Set<String> = []

    /// The page with the viewer's cards marked owned and the rest wanted.
    func grid(_ grid: PageGrid) -> PageGrid {
        PageGrid(layout: grid.layout, slots: grid.slots.map { slot in
            guard let card = slot.card else { return .empty }
            return Slot(card: card, state: ownedIDs.contains(card.id) ? .owned : .wanted)
        })
    }

    /// "You own 3 of 9", or nil while exploring without the highlight.
    func ownedLabel(_ grid: PageGrid) -> String? {
        guard highlightsOwned else { return nil }
        let progress = self.grid(grid).progress
        return "You own \(progress.owned) of \(progress.filled)"
    }
}

private struct PublicPageLookKey: EnvironmentKey {
    static let defaultValue = PublicPageLook()
}

extension EnvironmentValues {
    var publicPageLook: PublicPageLook {
        get { self[PublicPageLookKey.self] }
        set { self[PublicPageLookKey.self] = newValue }
    }
}

/// Keeps the look up to date with the switch and the cards the viewer owns.
private struct PublicPageLookModifier: ViewModifier {
    /// Set where the screen decides, not the switch.
    let override: Bool?
    @AppStorage(PublicPageLook.storageKey) private var isSwitchedOn = false
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    func body(content: Content) -> some View {
        let highlightsOwned = override ?? isSwitchedOn
        content.environment(\.publicPageLook, PublicPageLook(
            highlightsOwned: highlightsOwned,
            // Reads the whole list, so only while it's needed.
            ownedIDs: highlightsOwned ? OwnedSet(ownedCards).ids : []
        ))
    }
}

extension View {
    /// Follows the remembered switch, or `highlightsOwned` when it's given.
    func providesPublicPageLook(highlightsOwned: Bool? = nil) -> some View {
        modifier(PublicPageLookModifier(override: highlightsOwned))
    }
}
