import SwiftUI
import UIKit

/// Bindle color tokens (PRD: Design system; rules in DESIGN.md). Feature views
/// must use these, never hard-coded colors. Black and white (owner, 2026-12-10:
/// Squarespace-inspired) with one accent that marks state: owned, selected,
/// progress, links. Card art stays the loudest color on screen.
enum BindleColor {
    static let background = Color(BindleHex.background)
    static let surface = Color(BindleHex.surface)
    static let ink = Color(BindleHex.ink)
    static let secondaryInk = Color(BindleHex.secondaryInk)
    static let hairline = Color(BindleHex.hairline)
    /// Loading placeholders: a shade darker than hairline so they read on a phone.
    static let skeleton = Color(BindleHex.skeleton)
    /// Links, progress, the selected tab's underline and app tint: ink, like
    /// everything else that isn't an action button.
    static let accent = Color(BindleHex.accent)
    /// Quiet band behind hero art (card detail) and between sections.
    static let well = Color(BindleHex.well)
    /// The fill of a button that is neither solid nor outlined (sign-in).
    /// Stronger than `well`, so its shape reads in both modes.
    static let quietFill = Color(BindleHex.quietFill)
    /// The outline of anything you tap or type in: search and text fields,
    /// chips, option boxes. Meets 3:1 against background and surface (WCAG
    /// 1.4.11). `hairline` is only for dividers between rows.
    static let fieldBorder = Color(BindleHex.fieldBorder)
    /// Fill of action buttons (the primary button, Buy): solid ink. The app is
    /// all black and white; the cards bring the color (owner, 2026-12-12).
    static let accentFill = Color(BindleHex.accentFill)
    /// Text and glyphs on `accentFill`.
    static let onAccent = Color(BindleHex.onAccent)
    /// 1pt edge of an action button.
    static let actionBorder = Color(BindleHex.actionBorder)
    /// A switch's track when it's on. Its knob is always white, so in dark mode
    /// this is a mid gray rather than ink, where the knob would disappear.
    static let switchOn = Color(BindleHex.switchOn)
    /// Error text and invalid field outlines, always with words, never color alone.
    static let error = Color(BindleHex.error)
    /// Saved and synced confirmations.
    static let success = Color(BindleHex.success)
    /// The card frame drawn over the live camera, which is dark in either mode.
    static let cameraGuide = Color(BindleHex.cameraGuide)
    /// Behind the live camera, so the letterbox matches the feed.
    static let cameraBackground = Color(BindleHex.cameraBackground)
    /// Behind the faded art of a card you don't own. One mid gray in both modes,
    /// so the card looks the same on a black page, a white page and in Discover.
    static let missingCard = Color(BindleHex.missingCard)
    /// Dims the page behind a card shown large. Dark in both modes.
    static let scrim = Color(BindleHex.scrim).opacity(0.8)
}

/// The raw light/dark values behind `BindleColor`, so contrast can be unit tested.
struct HexPair: Equatable {
    let light: UInt32
    let dark: UInt32
}

enum BindleHex {
    static let background = HexPair(light: 0xFAFAF8, dark: 0x121212)
    static let surface = HexPair(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let ink = HexPair(light: 0x111111, dark: 0xF5F5F2)
    static let secondaryInk = HexPair(light: 0x575E6B, dark: 0x9CA3AF)
    static let hairline = HexPair(light: 0xE5E5E0, dark: 0x262626)
    static let skeleton = HexPair(light: 0xDADAD4, dark: 0x2E2E30)
    /// Ink: links, progress, the selected tab, selection. The app is black and
    /// white; card art is the color (owner, 2026-12-11).
    static let accent = HexPair(light: 0x111111, dark: 0xF5F5F2)
    static let well = HexPair(light: 0xF0EFEB, dark: 0x1A1A1A)
    static let quietFill = HexPair(light: 0xE2E1DC, dark: 0x303032)
    static let fieldBorder = HexPair(light: 0x858585, dark: 0x747474)
    /// Solid ink action buttons with background-colored text (owner,
    /// 2026-12-12: no blue anywhere).
    static let accentFill = HexPair(light: 0x111111, dark: 0xF5F5F2)
    static let onAccent = HexPair(light: 0xFAFAF8, dark: 0x121212)
    static let actionBorder = HexPair(light: 0x111111, dark: 0xF5F5F2)
    static let switchOn = HexPair(light: 0x111111, dark: 0x747474)
    static let error = HexPair(light: 0xC2261F, dark: 0xFF8A80)
    static let success = HexPair(light: 0x1E7A3C, dark: 0x6CCB8A)
    static let cameraGuide = HexPair(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let cameraBackground = HexPair(light: 0x000000, dark: 0x000000)
    static let missingCard = HexPair(light: 0x808080, dark: 0x808080)
    static let scrim = HexPair(light: 0x000000, dark: 0x000000)
}

/// An RGB color parsed from a 24-bit hex value such as `0xFAFAF8`.
struct RGB: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    /// WCAG 2.x relative luminance.
    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG contrast ratio, 1...21.
    func contrast(with other: RGB) -> Double {
        let (high, low) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (high + 0.05) / (low + 0.05)
    }

    var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1)
    }
}

extension UIColor {
    /// A UIKit color that follows the system light/dark appearance.
    convenience init(_ pair: HexPair) {
        let lightColor = RGB(hex: pair.light).uiColor
        let darkColor = RGB(hex: pair.dark).uiColor
        self.init { traits in traits.userInterfaceStyle == .dark ? darkColor : lightColor }
    }
}

extension Color {
    init(_ pair: HexPair) {
        self.init(light: pair.light, dark: pair.dark)
    }

    /// A color that follows the system light/dark appearance.
    init(light: UInt32, dark: UInt32) {
        let lightColor = RGB(hex: light).uiColor
        let darkColor = RGB(hex: dark).uiColor
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? darkColor : lightColor
        })
    }
}
