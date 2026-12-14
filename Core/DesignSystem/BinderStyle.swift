import SwiftUI

/// Binder colours, PRD v1.4 M (v1.1): constrained, not a theme system. A
/// cover colour from six muted solids, for telling binders apart on the
/// Binders screen and as a thin accent on the binder's header; and one page
/// background per binder from four neutral solids, since real binder pages
/// are black or white. No gradients, patterns, textures or images.
enum BinderCover: String, CaseIterable, Identifiable, Sendable {
    case slate, forest, navy, burgundy, charcoal, cream

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var color: Color { Color(hex) }

    /// Light and dark values. Each meets 3:1 against the app background in
    /// its mode (WCAG 1.4.11) except cream, which is drawn with an outline.
    var hex: HexPair {
        switch self {
        case .slate: HexPair(light: 0x4A5A70, dark: 0x8C9BB0)
        case .forest: HexPair(light: 0x2F5D3A, dark: 0x74A47E)
        case .navy: HexPair(light: 0x1F3A5F, dark: 0x7D9AC6)
        case .burgundy: HexPair(light: 0x7A2638, dark: 0xC67A88)
        case .charcoal: HexPair(light: 0x3A3A3C, dark: 0x9A9A9F)
        case .cream: HexPair(light: 0xE8DFC8, dark: 0xE8DFC8)
        }
    }

    /// Light enough to need an outline to show its edge.
    var needsOutline: Bool { self == .cream }
}

/// The page's background: the app's own page colour by default, or one of
/// three fixed neutrals. On a fixed one, the pockets are drawn in the matching
/// light or dark appearance so outlines, Wanted greying and text keep their
/// tested contrast.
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

/// A thin bar in the binder's cover colour; nothing when it has none.
struct CoverAccent: View {
    let cover: BinderCover?
    var axis: Axis = .horizontal
    var thickness: CGFloat = 4

    var body: some View {
        if let cover {
            Rectangle()
                .fill(cover.color)
                .overlay {
                    if cover.needsOutline { Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: 1) }
                }
                .frame(width: axis == .vertical ? thickness : nil, height: axis == .horizontal ? thickness : nil)
                .accessibilityHidden(true)
        }
    }
}
