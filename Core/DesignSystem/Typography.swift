import SwiftUI
import UIKit

/// Inter everywhere, Dynamic Type everywhere (PRD: Typography; owner's pick
/// 2026-12-10). Inter ships in the app under the SIL Open Font License; if a
/// face ever fails to load, iOS falls back to SF Pro at the same size.
enum BindleFont {
    /// Binder and page names.
    static let largeTitle = Font.inter(.largeTitle, .semibold)
    /// Section headers.
    static let title = Font.inter(.title3, .semibold)
    /// Body copy, 15pt at the default content size.
    static let body = Font.inter(.subheadline)
    /// Metadata and prices, 13pt at the default content size. Pair with `secondaryInk`.
    static let meta = Font.inter(.footnote)
    /// Prices: right-aligned, tabular numbers.
    static let price = Font.inter(.footnote).monospacedDigit()

    /// Body copy at another weight. Use this, not `.weight(_:)`, which a
    /// bundled font can't always honor.
    static func body(_ weight: Font.Weight) -> Font { .inter(.subheadline, weight) }
    /// Metadata at another weight.
    static func meta(_ weight: Font.Weight) -> Font { .inter(.footnote, weight) }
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
    static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }

    /// UIKit font for bars, scaled for the current text size.
    static func uiFont(_ style: UIFont.TextStyle, size: CGFloat, weight: Font.Weight) -> UIFont {
        let base = UIFont(name: name(for: weight), size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }

    /// Navigation and tab bar titles in Inter. Call once at launch.
    @MainActor
    static func applyToBars() {
        let navigation = UINavigationBar.appearance()
        navigation.titleTextAttributes = [.font: uiFont(.headline, size: 17, weight: .semibold)]
        navigation.largeTitleTextAttributes = [.font: uiFont(.largeTitle, size: 34, weight: .bold)]
        let tab = UITabBarItem.appearance()
        tab.setTitleTextAttributes([.font: uiFont(.caption2, size: 10, weight: .medium)], for: .normal)
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: uiFont(.body, size: 17, weight: .regular)], for: .normal)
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
