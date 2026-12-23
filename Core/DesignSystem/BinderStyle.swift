import SwiftUI

/// The page's background: black for new binders (owner, 2026-12-23), white, or
/// the app's own page colour, which follows light and dark mode. On black or
/// white, the pockets are drawn in the matching light or dark appearance so outlines, Wanted greying and text keep their
/// tested contrast. Real binder pages are black or white, so no gradients,
/// patterns or images (PRD v1.4 M).
enum PageBackground: String, CaseIterable, Identifiable, Sendable {
    case black, white, standard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Match light or dark mode"
        case .white: "White"
        case .black: "Black"
        }
    }

    /// Nil for `standard`, which follows the app's appearance.
    var hex: UInt32? {
        switch self {
        case .standard: nil
        case .white: 0xFFFFFF
        case .black: 0x000000
        }
    }

    /// A binder's saved value. Near black was removed on 2026-12-23 and shows as black.
    init(saved: String?) {
        self = saved == "nearBlack" ? .black : saved.flatMap(Self.init(rawValue:)) ?? .standard
    }

    /// The appearance pockets are drawn in on this background.
    var colorScheme: ColorScheme? {
        switch self {
        case .standard: nil
        case .white: .light
        case .black: .dark
        }
    }

    /// The page colour, falling back to the app's page surface.
    var fill: Color { hex.map { Color(RGB(hex: $0).uiColor) } ?? BindleColor.surface }
}

extension View {
    /// Draws content on a page background: its colour behind, and on a fixed
    /// one, the matching appearance for what's on it.
    @ViewBuilder
    func pageSurface(_ background: PageBackground) -> some View {
        if let scheme = background.colorScheme {
            environment(\.colorScheme, scheme)
        } else {
            self
        }
    }
}
