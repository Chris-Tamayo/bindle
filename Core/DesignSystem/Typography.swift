import SwiftUI
import UIKit

/// Inter everywhere, Dynamic Type everywhere (PRD: Typography; owner's pick
/// 2026-12-10). Inter ships in the app under the SIL Open Font License; if a
/// face ever fails to load, iOS falls back to SF Pro at the same size.
enum BindleFont {
    /// Binder and page names. Bold and geometric (owner, 2026-12-10: Squarespace-inspired).
    static let largeTitle = Font.inter(.largeTitle, .bold)
    /// Root tab titles (Binders, Wishlist, Profile): medium weight, tight
    /// tracking, after Squarespace's app. Pair with `screenTitleTracking`.
    static let screenTitle = Font.inter(.largeTitle, .medium)
    static let screenTitleTracking: CGFloat = -1
    /// Big figures such as the wishlist's cost to complete.
    static let display = Font.inter(.largeTitle).monospacedDigit()
    /// Section headings that carry a trailing arrow or count.
    static let sectionTitle = Font.inter(.subheadline, .semibold)
    /// Small UPPERCASE labels over list sections and fields. Uppercase the text yourself
    /// (`EyebrowLabel` does) so VoiceOver reads the words, not letters.
    static let eyebrow = Font.inter(.caption, .medium)
    /// Centered screen headings such as "Create your account".
    static let headline = Font.inter(.title, .bold)
    /// Section headers.
    static let title = Font.inter(.title3, .bold)
    /// Body copy, 15pt at the default content size.
    static let body = Font.inter(.subheadline)
    /// Metadata and prices, 13pt at the default content size. Pair with `secondaryInk`.
    static let meta = Font.inter(.footnote)
    /// Prices: right-aligned, tabular numbers.
    static let price = Font.inter(.footnote).monospacedDigit()
    /// Small tags on cards and rows ("Need", "On this page"), 11pt.
    static let badge = Font.inter(.caption2, .semibold)

    /// Body copy at another weight. Use this, not `.weight(_:)`, which a
    /// bundled font can't always honor.
    static func body(_ weight: Font.Weight) -> Font { .inter(.subheadline, weight) }
    /// Metadata at another weight.
    static func meta(_ weight: Font.Weight) -> Font { .inter(.footnote, weight) }
}

/// SF Symbol sizes (DESIGN.md: icons). Symbols stay in SF so they match the
/// system's glyph metrics; the size comes from a text style so they scale
/// with Dynamic Type. Use these, never `.font(.title3)` on an `Image`.
enum BindleIcon {
    /// Header and toolbar buttons, tab-like actions, empty pocket plus: 20pt.
    static let large = Font.system(.title3)
    /// Icons at the start of a row or inside a button: 17pt medium.
    static let row = Font.system(.body, weight: .medium)
    /// Small toggles such as the search layout switcher: 13pt medium.
    static let small = Font.system(.footnote, weight: .medium)
    /// Trailing chevrons on rows that open something.
    static let chevron = Font.system(.footnote, weight: .semibold)
    /// The chevron after a filter chip's label that opens a menu or sheet.
    static let disclosure = Font.system(.caption2, weight: .semibold)
    /// Glyphs inside status badges, such as the owned checkmark: 11pt bold.
    static let badge = Font.system(.caption2, weight: .bold)
}

/// Headings run slightly tight, as Squarespace's do (owner, 2026-12-10):
/// about -1% of the default point size. Body text keeps Inter's own spacing.
enum BindleTracking {
    static let largeTitle: CGFloat = -0.4
    static let headline: CGFloat = -0.3
    static let title: CGFloat = -0.2
}

/// The bundled Inter faces.
enum InterFace {
    static let regular = "Inter-Regular"
    static let medium = "Inter-Medium"
    static let semibold = "Inter-SemiBold"
    static let bold = "Inter-Bold"

    /// The closest bundled face. Lighter weights use Regular, heavier use Bold.
    static func name(for weight: Font.Weight) -> String {
        switch weight {
        case .medium: medium
        case .semibold: semibold
        case .bold, .heavy, .black: bold
        default: regular
        }
    }

    /// Apple's default (Large) point size for each text style; `relativeTo`
    /// scales it with Dynamic Type.
    static func size(for style: Font.TextStyle) -> CGFloat { sizes[style] ?? 17 }

    private static let sizes: [Font.TextStyle: CGFloat] = [
        .largeTitle: 34, .title: 28, .title2: 22, .title3: 20, .headline: 17, .body: 17,
        .callout: 16, .subheadline: 15, .footnote: 13, .caption: 12, .caption2: 11,
    ]

    /// UIKit font for bars, scaled for the current text size.
    static func uiFont(_ style: UIFont.TextStyle, size: CGFloat, weight: Font.Weight) -> UIFont {
        let base = UIFont(name: name(for: weight), size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }

    /// Segmented control titles: 13pt, growing with Dynamic Type up to 17pt.
    static func segmentFont(_ weight: Font.Weight) -> UIFont {
        let base = UIFont(name: name(for: weight), size: 13) ?? .systemFont(ofSize: 13)
        return UIFontMetrics(forTextStyle: .footnote).scaledFont(for: base, maximumPointSize: 17)
    }

    /// Navigation and tab bar titles in Inter. Call once at launch.
    @MainActor
    static func applyToBars() {
        let navigation = UINavigationBar.appearance()
        navigation.titleTextAttributes = [.font: uiFont(.headline, size: 17, weight: .semibold), .kern: -0.2]
        navigation.largeTitleTextAttributes = [.font: uiFont(.largeTitle, size: 34, weight: .bold), .kern: BindleTracking.largeTitle]
        let tab = UITabBarItem.appearance()
        tab.setTitleTextAttributes([.font: uiFont(.caption2, size: 10, weight: .medium)], for: .normal)
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: uiFont(.body, size: 17, weight: .regular)], for: .normal)
        // Segmented pickers (Binders/Pages, language) are UIKit controls that ignore SwiftUI's
        // font. Their height is fixed, so cap the size as the system font does, or text clips.
        let segments = UISegmentedControl.appearance()
        segments.setTitleTextAttributes([.font: segmentFont(.medium)], for: .normal)
        segments.setTitleTextAttributes([.font: segmentFont(.semibold)], for: .selected)
    }
}

extension Font {
    /// Inter at a text style's size and weight, scaling with Dynamic Type.
    /// Headline is semibold by default, as Apple's is.
    static func inter(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        let resolved = weight ?? (style == .headline ? .semibold : .regular)
        return .custom(InterFace.name(for: resolved), size: InterFace.size(for: style), relativeTo: style)
    }
}
