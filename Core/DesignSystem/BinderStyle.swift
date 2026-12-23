import SwiftUI

/// The page's background: the app's own page colour by default, or one of
/// three fixed neutrals. On a fixed one, the pockets are drawn in the matching
/// light or dark appearance so outlines, Wanted greying and text keep their
/// tested contrast. Real binder pages are black or white, so no gradients,
/// patterns or images (PRD v1.4 M).
enum PageBackground: String, CaseIterable, Identifiable, Sendable {
    case standard, white, nearBlack, black

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Default"
        case .white: "White"
        case .nearBlack: "Near black"
        case .black: "Black"
        }
    }

    /// Nil for the default, which follows the app's appearance.
    var hex: UInt32? {
        switch self {
        case .standard: nil
        case .white: 0xFFFFFF
        case .nearBlack: 0x121212
        case .black: 0x000000
        }
    }

    /// The appearance pockets are drawn in on this background.
    var colorScheme: ColorScheme? {
        switch self {
        case .standard: nil
        case .white: .light
        case .nearBlack, .black: .dark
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
