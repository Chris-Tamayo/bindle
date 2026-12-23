import SwiftData
import SwiftUI

/// How other people's pages look on Discover, search and profiles: full color
/// for everyone by default, or with the cards the viewer owns highlighted
/// (Chris, 2026-12-23). A public page's own owned marks are its creator's, so
/// they are never shown as the viewer's.
struct PublicPageLook: Equatable, Sendable {
    /// Remembered on this device, for every public page.
    static let storageKey = "discover.highlightOwned"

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

    static func ownedIDs(in grids: [PageGrid]) -> Set<String> {
        Set(grids.flatMap(\.slots).filter { $0.state == .owned }.compactMap { $0.card?.id })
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

/// Keeps the look up to date with the switch and the viewer's own pages.
private struct PublicPageLookModifier: ViewModifier {
    @AppStorage(PublicPageLook.storageKey) private var highlightsOwned = false
    @Query private var pages: [Page]

    func body(content: Content) -> some View {
        content.environment(\.publicPageLook, PublicPageLook(
            highlightsOwned: highlightsOwned,
            // Reads every page, so only while it's needed.
            ownedIDs: highlightsOwned ? PublicPageLook.ownedIDs(in: pages.map(\.grid)) : []
        ))
    }
}

extension View {
    func providesPublicPageLook() -> some View { modifier(PublicPageLookModifier()) }
}
